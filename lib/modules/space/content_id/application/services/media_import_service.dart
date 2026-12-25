import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/media_file.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'id3_metadata_reader.dart';
import 'media_library_service.dart';
import 'media_metadata_service.dart';

/// Copies a user-selected source file into Content ID-managed storage and
/// registers its metadata in Workspace's shared workspace.db database.
/// Imports local audio/video files into Content ID's managed media library.
/// Import metadata and copied media are registered together so library entries remain usable.
class MediaImportService {
  MediaImportService({
    required StorageManager storageManager,
    required MediaLibraryService mediaLibrary,
    Id3MetadataReader metadataReader = const Id3MetadataReader(),
    MediaMetadataService? metadataService,
  })  : _storageManager = storageManager,
        _mediaLibrary = mediaLibrary,
        _metadataReader = metadataReader,
        _metadataService = metadataService ?? MediaMetadataService();

  final StorageManager _storageManager;
  final MediaLibraryService _mediaLibrary;
  final Id3MetadataReader _metadataReader;
  final MediaMetadataService _metadataService;
  final Random _random = Random.secure();

  String _newMediaId() {
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final entropy = _random.nextInt(0x7fffffff).toRadixString(16);
    return 'media_${timestamp}_${entropy}';
  }

  /// Registers an existing Studio recording in Content ID without copying its audio.
  Future<MediaFile> registerExistingStudioRecording({
    required String sourcePath,
    int? durationMs,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Studio recording does not exist.', sourcePath);
    }
    final sourceSize = await source.length();
    if (sourceSize <= 0) {
      throw FileSystemException('Empty recordings cannot be registered.', sourcePath);
    }
    if (durationMs != null && durationMs < 0) {
      throw ArgumentError.value(durationMs, 'durationMs');
    }
    final audioDirectory = await _storageManager.directoryFor('audio');
    final audioRoot = p.normalize(audioDirectory.absolute.path);
    final normalizedSource = p.normalize(source.absolute.path);
    if (!p.isWithin(audioRoot, normalizedSource)) {
      throw ArgumentError('Only managed Studio audio can be shared with Content ID.');
    }
    final id = _newMediaId();
    final extension = p.extension(sourcePath).toLowerCase();
    final checksum = await sha256.bind(source.openRead()).first;
    final now = DateTime.now().toUtc();
    final mediaFile = MediaFile(
      id: id,
      mediaType: MediaType.audio,
      originalName: p.basename(sourcePath),
      storagePath: source.absolute.path,
      mimeType: _mimeType(extension, MediaType.audio),
      fileExtension: extension.isEmpty ? null : extension.replaceFirst('.', ''),
      fileSizeBytes: sourceSize,
      durationMs: durationMs,
      checksumSha256: checksum.toString(),
      isSharedSource: true,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    );
    await _mediaLibrary.register(mediaFile);
    return mediaFile;
  }

  Future<MediaFile> importFile({
    required String sourcePath,
    required MediaType mediaType,
    int? durationMs,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Selected media file does not exist.', sourcePath);
    }
    final sourceSize = await source.length();
    if (sourceSize <= 0) {
      throw FileSystemException('Empty media files cannot be imported.', sourcePath);
    }

    final id = _newMediaId();
    final extension = p.extension(sourcePath).toLowerCase();
    final destination = await _storageManager.allocateMediaFile(
      id: id,
      extension: extension.isEmpty ? '.bin' : extension,
      isVideo: mediaType == MediaType.video,
      isImage: mediaType == MediaType.image,
    );

    try {
      final copied = await source.copy(destination.path);
      final checksum = await sha256.bind(copied.openRead()).first;
      final now = DateTime.now().toUtc();
      final mediaFile = MediaFile(
        id: id,
        mediaType: mediaType,
        originalName: p.basename(sourcePath),
        storagePath: copied.path,
        mimeType: _mimeType(extension, mediaType),
        fileExtension: extension.isEmpty ? null : extension.replaceFirst('.', ''),
        fileSizeBytes: await copied.length(),
        durationMs: durationMs,
        checksumSha256: checksum.toString(),
        importStatus: MediaImportStatus.imported,
        createdAt: now,
        updatedAt: now,
      );

      await _mediaLibrary.register(mediaFile);
      if (mediaType == MediaType.audio &&
          const {'mp3'}.contains(extension.replaceFirst('.', ''))) {
        // ID3 tags are optional enrichment; metadata failure must not roll back
        // an otherwise successful media import.
        try {
          final tags = await _metadataReader.readFile(copied.path);
          if (!tags.isEmpty) await _metadataService.saveAudioTags(id, tags);
        } catch (_) {
          // Keep the original media and checksum safely registered.
        }
      }
      return mediaFile;
    } catch (_) {
      await _mediaLibrary.removeRecord(id).catchError((_) {});
      if (await destination.exists()) await destination.delete();
      rethrow;
    }
  }

  String? _mimeType(String extension, MediaType type) {
    final normalized = extension.replaceFirst('.', '');
    const audioTypes = {
      'mp3': 'audio/mpeg',
      'wav': 'audio/wav',
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'flac': 'audio/flac',
      'ogg': 'audio/ogg',
    };
    const videoTypes = {
      'mp4': 'video/mp4', 'mov': 'video/quicktime', 'mkv': 'video/x-matroska',
      'webm': 'video/webm', 'avi': 'video/x-msvideo',
    };
    const imageTypes = {
      'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
      'webp': 'image/webp', 'gif': 'image/gif', 'bmp': 'image/bmp',
      'tif': 'image/tiff', 'tiff': 'image/tiff', 'heic': 'image/heic', 'heif': 'image/heif',
    };
    return switch (type) {
      MediaType.audio => audioTypes[normalized],
      MediaType.video => videoTypes[normalized],
      MediaType.image => imageTypes[normalized],
    };
  }
}
