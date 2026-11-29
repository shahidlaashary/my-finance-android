import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../infrastructure/storage/studio_storage_manager.dart';
import '../../domain/entities/studio_fingerprint.dart';
import '../../domain/entities/studio_media_file.dart';
import 'studio_media_library_service.dart';
import '../../domain/repositories/studio_fingerprint_repository.dart';
import '../../infrastructure/database/studio_database_manager.dart';
import '../../infrastructure/repositories/sqlite_studio_fingerprint_repository.dart';

/// Application boundary for fingerprint metadata and segment indexing.
///
/// This service does not decode media or calculate fingerprints. Dedicated
/// audio/video engines will produce artifacts and call this catalogue service.
class StudioFingerprintCatalogueService {
  StudioFingerprintCatalogueService({
    StudioFingerprintRepository? repository,
    StudioMediaLibraryService? mediaLibrary,
  })  : _repository = repository,
        _mediaLibrary = mediaLibrary;

  final StudioFingerprintRepository? _repository;
  final StudioMediaLibraryService? _mediaLibrary;

  Future<StudioFingerprintRepository> get _readyRepository async {
    final supplied = _repository;
    if (supplied != null) return supplied;

    final database = await StudioDatabaseManager.instance.initialize();
    return SqliteStudioFingerprintRepository(database);
  }

  Future<void> register(StudioFingerprint fingerprint) async {
    if (fingerprint.id.trim().isEmpty ||
        fingerprint.mediaFileId.trim().isEmpty ||
        fingerprint.algorithmKey.trim().isEmpty ||
        fingerprint.algorithmVersion.trim().isEmpty ||
        fingerprint.fingerprintFormat.trim().isEmpty ||
        fingerprint.dataFilePath.trim().isEmpty) {
      throw ArgumentError('Fingerprint identity, algorithm and storage fields are required.');
    }
    if (fingerprint.frameCount < 0 ||
        (fingerprint.durationMs != null && fingerprint.durationMs! < 0) ||
        (fingerprint.sampleRate != null && fingerprint.sampleRate! <= 0) ||
        (fingerprint.channels != null && fingerprint.channels! <= 0)) {
      throw ArgumentError('Fingerprint technical values are invalid.');
    }

    final source = await (_mediaLibrary ?? StudioMediaLibraryService())
        .getById(fingerprint.mediaFileId);
    if (source == null) {
      throw StateError('Source Studio media file not found: ${fingerprint.mediaFileId}');
    }
    final sourceType = source.mediaType;
    // Audio Match may index the embedded audio track of a video source.
    // The fingerprint artifact remains audio-typed while its source media is video.
    final isEmbeddedVideoAudio =
        sourceType == StudioMediaType.video &&
        fingerprint.mediaType == StudioMediaType.audio;
    if (sourceType != fingerprint.mediaType && !isEmbeddedVideoAudio) {
      throw ArgumentError('Fingerprint media type must match its source media.');
    }

    await (await _readyRepository).register(fingerprint);
  }

  Future<StudioFingerprint?> getById(String id) async =>
      (await _readyRepository).getById(id);

  Future<List<StudioFingerprint>> getAll({
    StudioMediaType? mediaType,
    int limit = 500,
    int offset = 0,
  }) async =>
      (await _readyRepository).getAll(
        mediaType: mediaType,
        limit: limit,
        offset: offset,
      );

  Future<StudioFingerprint?> getForMedia({
    required String mediaFileId,
    required String algorithmKey,
    required String algorithmVersion,
  }) async =>
      (await _readyRepository).getForMedia(
        mediaFileId: mediaFileId,
        algorithmKey: algorithmKey,
        algorithmVersion: algorithmVersion,
      );

  Future<List<StudioFingerprint>> getForMediaFile(String mediaFileId) async =>
      (await _readyRepository).getForMediaFile(mediaFileId);

  /// Reads an artifact only when its catalogue state, managed path and
  /// SHA-256 checksum are all valid. Corrupt bytes are never passed to matchers.
  Future<Uint8List> readVerifiedArtifact(
    StudioFingerprint fingerprint, {
    StudioStorageManager? storageManager,
  }) async {
    if (fingerprint.status != StudioFingerprintStatus.generated &&
        fingerprint.status != StudioFingerprintStatus.indexed) {
      throw StateError('Fingerprint is not in a readable state.');
    }
    final checksum = fingerprint.checksumSha256?.trim().toLowerCase();
    if (checksum == null || checksum.isEmpty) {
      throw StateError('Fingerprint checksum is missing.');
    }
    final storage = storageManager ?? StudioStorageManager();
    final root = await storage.rootDirectory;
    final rootPath = p.normalize(root.absolute.path);
    final artifactPath = p.normalize(p.absolute(fingerprint.dataFilePath));
    if (!p.isWithin(rootPath, artifactPath)) {
      throw StateError('Fingerprint artifact is outside Studio-managed storage.');
    }
    final entityType =
        await FileSystemEntity.type(artifactPath, followLinks: false);
    if (entityType == FileSystemEntityType.notFound) {
      throw FileSystemException('Fingerprint artifact is missing.', artifactPath);
    }
    if (entityType != FileSystemEntityType.file) {
      throw StateError('Fingerprint artifact must be a regular managed file.');
    }
    final file = File(artifactPath);
    final actual = await sha256.bind(file.openRead()).first;
    if (actual.toString() != checksum) {
      throw StateError('Fingerprint artifact checksum mismatch.');
    }
    return file.readAsBytes();
  }

  /// Removes invalid catalogue metadata and its managed artifact so engines
  /// can safely regenerate it on the next request.
  Future<void> discardInvalidArtifact(
    StudioFingerprint fingerprint, {
    StudioStorageManager? storageManager,
  }) async {
    final storage = storageManager ?? StudioStorageManager();
    await remove(fingerprint.id);
    try {
      await storage.deleteManagedFile(fingerprint.dataFilePath);
    } on ArgumentError {
      // Never delete paths outside the managed Studio storage root.
    }
  }

  Future<void> replaceSegments(
    String fingerprintId,
    List<StudioFingerprintSegment> segments,
  ) async {
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (segment.fingerprintId != fingerprintId ||
          segment.segmentIndex != i ||
          segment.startMs < 0 ||
          segment.endMs <= segment.startMs ||
          segment.dataOffsetBytes < 0 ||
          segment.dataLengthBytes <= 0) {
        throw ArgumentError('Fingerprint segments must be ordered and contain valid ranges.');
      }
      if (i > 0 && segment.startMs < segments[i - 1].startMs) {
        throw ArgumentError('Fingerprint segments must be sorted by start time.');
      }
    }
    await (await _readyRepository).replaceSegments(fingerprintId, segments);
  }

  Future<List<StudioFingerprintSegment>> getSegments(
    String fingerprintId,
  ) async =>
      (await _readyRepository).getSegments(fingerprintId);
 
  Future<void> remove(String id) async =>
      (await _readyRepository).remove(id);

  Future<void> updateStatus(
    String id,
    StudioFingerprintStatus status,
  ) async =>
      (await _readyRepository).updateStatus(id, status);
}
