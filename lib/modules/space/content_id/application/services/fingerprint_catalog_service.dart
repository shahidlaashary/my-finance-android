import 'package:my_finance/core/services/app_refresh_service.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../infrastructure/storage/storage_manager.dart';
import '../../domain/entities/fingerprint.dart';
import '../../domain/entities/audio_fingerprint_identity.dart';
import '../../domain/entities/media_file.dart';
import 'media_library_service.dart';
import '../../domain/repositories/fingerprint_repository.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../../infrastructure/repositories/sqlite_fingerprint_repository.dart';

/// Application boundary for fingerprint metadata and segment indexing.
///
/// This service does not decode media or calculate fingerprints. Dedicated
/// audio/video engines will produce artifacts and call this catalog service.
/// Validates and persists versioned fingerprints for Content ID media records.
///
/// Fingerprint files live in managed storage while their searchable metadata is
/// stored through the repository, allowing algorithms to evolve by version.
/// Maintains the Content ID fingerprint catalog and its links to imported media.
/// Fingerprint identity/version data is kept with stored results for repeatable matching.
class FingerprintCatalogService {
  FingerprintCatalogService({
    FingerprintRepository? repository,
    MediaLibraryService? mediaLibrary,
  })  : _repository = repository,
        _mediaLibrary = mediaLibrary;

  final FingerprintRepository? _repository;
  final MediaLibraryService? _mediaLibrary;

  Future<FingerprintRepository> get _readyRepository async {
    final supplied = _repository;
    if (supplied != null) return supplied;

    final database = await MySpaceService.instance.database;
    return SqliteFingerprintRepository(database);
  }

  Future<void> register(Fingerprint fingerprint) async {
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

    final source = await (_mediaLibrary ?? MediaLibraryService())
        .getById(fingerprint.mediaFileId);
    if (source == null) {
      throw StateError('Source Content ID media file not found: ${fingerprint.mediaFileId}');
    }
    final sourceType = source.mediaType;
    // Audio Match may index the embedded audio track of a video source.
    // The fingerprint artifact remains audio-typed while its source media is video.
    final isEmbeddedVideoAudio =
        sourceType == MediaType.video &&
        fingerprint.mediaType == MediaType.audio;
    if (sourceType != fingerprint.mediaType && !isEmbeddedVideoAudio) {
      throw ArgumentError('Fingerprint media type must match its source media.');
    }

    await (await _readyRepository).register(fingerprint);
  
    AppRefreshController.notifyChanged();
  }

  Future<Fingerprint?> getById(String id) async =>
      (await _readyRepository).getById(id);

  Future<List<Fingerprint>> getAll({
    MediaType? mediaType,
    int limit = 500,
    int offset = 0,
  }) async =>
      (await _readyRepository).getAll(
        mediaType: mediaType,
        limit: limit,
        offset: offset,
      );

  Future<Fingerprint?> getForMedia({
    required String mediaFileId,
    required String algorithmKey,
    required String algorithmVersion,
  }) async =>
      (await _readyRepository).getForMedia(
        mediaFileId: mediaFileId,
        algorithmKey: algorithmKey,
        algorithmVersion: algorithmVersion,
      );

  Future<List<Fingerprint>> getForMediaFile(String mediaFileId) async =>
      (await _readyRepository).getForMediaFile(mediaFileId);

  /// Reads an artifact only when its catalog state, managed path and
  /// SHA-256 checksum are all valid. Corrupt bytes are never passed to matchers.
  Future<Uint8List> readVerifiedArtifact(
    Fingerprint fingerprint, {
    StorageManager? storageManager,
  }) async {
    if (fingerprint.status != FingerprintStatus.generated &&
        fingerprint.status != FingerprintStatus.indexed) {
      throw StateError('Fingerprint is not in a readable state.');
    }
    final checksum = fingerprint.checksumSha256?.trim().toLowerCase();
    if (checksum == null || checksum.isEmpty) {
      throw StateError('Fingerprint checksum is missing.');
    }
    final storage = storageManager ?? StorageManager();
    final root = await storage.rootDirectory;
    final rootPath = p.normalize(root.absolute.path);
    final artifactPath = p.normalize(p.absolute(fingerprint.dataFilePath));
    if (!p.isWithin(rootPath, artifactPath)) {
      throw StateError('Fingerprint artifact is outside Content ID-managed storage.');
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
    // Read once, then verify the exact bytes that will be passed to the
    // matcher. This avoids a second full disk read and closes the gap between
    // streaming checksum verification and a later readAsBytes call.
    final bytes = await file.readAsBytes();
    final actual = sha256.convert(bytes);
    if (actual.toString() != checksum) {
      throw StateError('Fingerprint artifact checksum mismatch.');
    }
    return bytes;
  }

  /// Removes invalid catalog metadata and its managed artifact so engines
  /// can safely regenerate it on the next request.
  Future<void> discardInvalidArtifact(
    Fingerprint fingerprint, {
    StorageManager? storageManager,
  }) async {
    final storage = storageManager ?? StorageManager();
    await remove(fingerprint.id);
    try {
      await storage.deleteManagedFile(fingerprint.dataFilePath);
    } on ArgumentError {
      // Never delete paths outside the managed Content ID storage root.
    }
  }

  /// Creates a persistent inverted index from the frequency bins in an
  /// audio landmark artifact. The index is rebuilt only when absent.
  Future<bool> hasLandmarkIndex(String fingerprintId) async =>
      (await _readyRepository).hasLandmarkIndex(fingerprintId);

  Future<void> ensureLandmarkIndex(
    Fingerprint fingerprint, {
    StorageManager? storageManager,
  }) async {
    final repository = await _readyRepository;
    if (fingerprint.mediaType != MediaType.audio ||
        !AudioFingerprintIdentity.supportsFormat(fingerprint.fingerprintFormat)) {
      return;
    }

    // An existing index is sufficient evidence that indexing completed. Keep
    // the catalog lifecycle state in sync if an earlier run wrote the index
    // but did not persist the final status transition.
    if (!await repository.hasLandmarkIndex(fingerprint.id)) {
      final bytes = await readVerifiedArtifact(
        fingerprint,
        storageManager: storageManager,
      );
      if (bytes.length % 8 != 0) {
        throw const FormatException('Audio fingerprint artifact has an invalid record length.');
      }
      final data = ByteData.sublistView(bytes);
      final bins = <int>{};
      for (var offset = 0; offset < bytes.length; offset += 8) {
        bins.add(data.getUint16(offset + 4, Endian.little));
      }
      if (bins.isEmpty) {
        throw const FormatException('Audio fingerprint contains no indexable landmarks.');
      }
      await repository.replaceLandmarkBins(
        fingerprint.id,
        fingerprint.algorithmKey,
        fingerprint.algorithmVersion,
        bins,
      );
    }

    // Only mark the reference indexed after the persistent inverted index is
    // present (or was already present). Failed indexing leaves it generated.
    await repository.updateStatus(fingerprint.id, FingerprintStatus.indexed);
  }

  Future<List<String>> findAudioMediaIdsMissingLandmarkIndex({
    required String algorithmKey,
    required String algorithmVersion,
    required String excludedMediaId,
  }) async =>
      (await _readyRepository).findMediaIdsMissingLandmarkIndex(
        algorithmKey: algorithmKey,
        algorithmVersion: algorithmVersion,
        excludedMediaId: excludedMediaId,
      );

  Future<Set<String>> findAudioMediaIdsByBins({
    required String algorithmKey,
    required String algorithmVersion,
    required Set<int> bins,
  }) async =>
      (await _readyRepository).findMediaIdsByLandmarkBins(
        algorithmKey: algorithmKey,
        algorithmVersion: algorithmVersion,
        bins: bins,
      );

  Future<void> replaceSegments(
    String fingerprintId,
    List<FingerprintSegment> segments,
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

  Future<List<FingerprintSegment>> getSegments(
    String fingerprintId,
  ) async =>
      (await _readyRepository).getSegments(fingerprintId);
 
  Future<void> remove(String id) async {
    await (await _readyRepository).remove(id);
    AppRefreshController.notifyChanged();
  }

  Future<void> updateStatus(
    String id,
    FingerprintStatus status,
  ) async {
    await (await _readyRepository).updateStatus(id, status);
    AppRefreshController.notifyChanged();
  }
}
