import 'dart:io';
import 'dart:typed_data';

import '../../domain/entities/fingerprint.dart';
import '../../domain/entities/media_file.dart';
import '../../domain/entities/audio_fingerprint_identity.dart';
import '../../engines/audio_fingerprint/audio_fingerprint_engine.dart';
import '../../engines/audio_fingerprint/audio_fingerprint_matcher.dart';
import '../../engines/audio_fingerprint/auto_audio_decoder.dart';
import '../../engines/audio_fingerprint/spectral_landmark_fingerprint.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'media_library_service.dart';
import 'fingerprint_catalog_service.dart';
import 'comparison_history_service.dart';
import 'processing_cancelled_exception.dart';

class AudioCandidate {
  const AudioCandidate({required this.media, required this.match});
  final MediaFile media;
  final AudioFingerprintMatch match;
}

class AudioScanResult {
  const AudioScanResult({
    required this.matches,
    required this.comparedCount,
    required this.skippedCount,
  });
  final List<AudioCandidate> matches;
  final int comparedCount;
  final int skippedCount;
}

/// Runs audio fingerprint searches against the Content ID media library.
/// Matching uses stored fingerprint metadata and records scan results separately from ad-hoc comparisons.
/// Coordinates audio fingerprint generation, library scans and comparisons.
///
/// Algorithm identity is versioned so stored fingerprints are only compared
/// with compatible data; comparison history is recorded separately.
/// Runs audio fingerprint searches against the Content ID media library.
/// Persists completed comparisons and reports progress/cancellation to callers.
/// Orchestrates audio fingerprint scans and compares candidates against the local library.
/// It coordinates decoding, fingerprint generation and match scoring without owning UI state.
class AudioMatchService {
  AudioMatchService({
    MediaLibraryService? mediaLibrary,
    FingerprintCatalogService? fingerprints,
    StorageManager? storage,
    ComparisonHistoryService? comparisonHistory,
  }) : mediaLibrary=mediaLibrary??MediaLibraryService(),
       fingerprints=fingerprints??FingerprintCatalogService(),
       storage=storage??StorageManager(),
       _comparisonHistory=comparisonHistory??ComparisonHistoryService();
  final MediaLibraryService mediaLibrary;
  final FingerprintCatalogService fingerprints;
  final StorageManager storage;
  final ComparisonHistoryService _comparisonHistory;
  static const algorithmKey = AudioFingerprintIdentity.algorithmKey;
  static const algorithmVersion = AudioFingerprintIdentity.algorithmVersion;
  AudioFingerprintEngine get _engine=>AudioFingerprintEngine(
    decoder:const AutoAudioDecoder(),
    algorithm:const SpectralLandmarkFingerprint(),
    storageManager:storage,
    mediaLibrary:mediaLibrary,
    fingerprintCatalog:fingerprints,
  );
  static const int scanPageSize = 100;

  /// Reads the complete audio catalog in bounded pages. A single-page cap
  /// silently omitted older files from library-wide matching once the library
  /// grew beyond 100 items.
  Future<List<MediaFile>> audioFiles() async {
    final files = <MediaFile>[];
    for (final type in [MediaType.audio, MediaType.video]) {
      var offset = 0;
      while (true) {
        final page = await mediaLibrary.browse(
          mediaType: type,
          importStatus: MediaImportStatus.imported,
          limit: scanPageSize,
          offset: offset,
        );
        files.addAll(page);
        if (page.length < scanPageSize) break;
        offset += page.length;
      }
    }
    return files;
  }

  Future<Fingerprint?> fingerprintFor(String mediaId)=>fingerprints.getForMedia(mediaFileId:mediaId,algorithmKey:algorithmKey,algorithmVersion:algorithmVersion);
  Future<List<Map<String,Object?>>> comparisonHistory() async =>
      (await _comparisonHistory.comparisonHistory())
          .where((row) => row['algorithm_key'] == algorithmKey)
          .toList(growable: false);
  Future<Fingerprint> identify(
    String mediaId, {
    Future<bool> Function()? shouldCancel,
  }) => _engine.generateForMedia(mediaId, shouldCancel: shouldCancel);

  Future<AudioScanResult> scanMatches(
    String mediaId, {
    void Function(int completed, int total)? onProgress,
    Future<bool> Function()? shouldCancel,
  }) async {
    if (shouldCancel != null && await shouldCancel()) {
      throw const ProcessingCancelledException();
    }
    final queryMedia = await mediaLibrary.getById(mediaId);
    if (queryMedia == null ||
        queryMedia.importStatus != MediaImportStatus.imported) {
      throw ArgumentError('Selected audio/video source is not imported.');
    }

    final queryFingerprint = await identify(
      mediaId,
      shouldCancel: shouldCancel,
    );
    // The selected Audio Match reference is also part of the searchable
    // reference library, so persist its inverted index before matching.
    await fingerprints.ensureLandmarkIndex(
      queryFingerprint,
      storageManager: storage,
    );
    final queryArtifact = await fingerprints.readVerifiedArtifact(
      queryFingerprint,
      storageManager: storage,
    );
    final queryBins = _landmarkBins(queryArtifact);
    final total = ((await mediaLibrary.count(
      mediaType: MediaType.audio,
      importStatus: MediaImportStatus.imported,
    )) + (await mediaLibrary.count(
      mediaType: MediaType.video,
      importStatus: MediaImportStatus.imported,
    )) - 1).clamp(0, 0x7fffffff).toInt();

    // Only visit media whose current fingerprint is missing, stale or not
    // indexed. A ready library therefore avoids one fingerprint lookup per
    // item on every scan; SQLite returns the work queue in one query.
    final pendingMediaIds =
        await fingerprints.findAudioMediaIdsMissingLandmarkIndex(
      algorithmKey: algorithmKey,
      algorithmVersion: algorithmVersion,
      excludedMediaId: mediaId,
    );
    var prepared = (total - pendingMediaIds.length).clamp(0, total).toInt();
    var skipped = 0;
    onProgress?.call(prepared, total * 2);
    for (final pendingMediaId in pendingMediaIds) {
      if (shouldCancel != null && await shouldCancel()) {
        throw const ProcessingCancelledException();
      }
      try {
        final file = await mediaLibrary.getById(pendingMediaId);
        if (file == null ||
            file.importStatus != MediaImportStatus.imported) {
          continue;
        }
        var fingerprint = await fingerprintFor(file.id);
        if (fingerprint == null ||
            fingerprint.sourceChecksumSha256 != file.checksumSha256 ||
            (fingerprint.status != FingerprintStatus.generated &&
                fingerprint.status != FingerprintStatus.indexed)) {
          fingerprint = await identify(file.id, shouldCancel: shouldCancel);
        }
        await fingerprints.ensureLandmarkIndex(
          fingerprint,
          storageManager: storage,
        );
      } catch (error) {
        if (error is ProcessingCancelledException) rethrow;
        skipped++;
      } finally {
        prepared++;
        onProgress?.call(prepared, total * 2);
      }
    }

    final candidateMediaIds = (await fingerprints.findAudioMediaIdsByBins(
      algorithmKey: algorithmKey,
      algorithmVersion: algorithmVersion,
      bins: queryBins,
    ))
        .where((id) => id != mediaId)
        .toList()
      ..sort();
    final candidates = <AudioCandidate>[];
    var compared = 0;
    var completed = prepared;
    for (final candidateId in candidateMediaIds) {
      if (shouldCancel != null && await shouldCancel()) {
        throw const ProcessingCancelledException();
      }
      try {
        final media = await mediaLibrary.getById(candidateId);
        if (media == null ||
            media.importStatus != MediaImportStatus.imported) {
          continue;
        }
        var fingerprint = await fingerprintFor(candidateId);
        if (fingerprint == null) continue;
        if (fingerprint.sourceChecksumSha256 != media.checksumSha256 ||
            (fingerprint.status != FingerprintStatus.generated &&
                fingerprint.status != FingerprintStatus.indexed)) {
          fingerprint = await identify(
            candidateId,
            shouldCancel: shouldCancel,
          );
        }
        late final Uint8List candidateArtifact;
        try {
          candidateArtifact = await fingerprints.readVerifiedArtifact(
            fingerprint,
            storageManager: storage,
          );
        } on FileSystemException {
          fingerprint = await identify(
            candidateId,
            shouldCancel: shouldCancel,
          );
          await fingerprints.ensureLandmarkIndex(
            fingerprint,
            storageManager: storage,
          );
          candidateArtifact = await fingerprints.readVerifiedArtifact(
            fingerprint,
            storageManager: storage,
          );
        } on StateError {
          fingerprint = await identify(
            candidateId,
            shouldCancel: shouldCancel,
          );
          await fingerprints.ensureLandmarkIndex(
            fingerprint,
            storageManager: storage,
          );
          candidateArtifact = await fingerprints.readVerifiedArtifact(
            fingerprint,
            storageManager: storage,
          );
        } on ArgumentError {
          fingerprint = await identify(
            candidateId,
            shouldCancel: shouldCancel,
          );
          await fingerprints.ensureLandmarkIndex(
            fingerprint,
            storageManager: storage,
          );
          candidateArtifact = await fingerprints.readVerifiedArtifact(
            fingerprint,
            storageManager: storage,
          );
        }
        final result = await _comparePreparedFingerprints(
          mediaId,
          candidateId,
          queryFingerprint,
          fingerprint,
          queryArtifact: queryArtifact,
          referenceArtifact: candidateArtifact,
          shouldCancel: shouldCancel,
        );
        compared++;
        if (result.isMatch) {
          candidates.add(AudioCandidate(media: media, match: result));
        }
      } catch (error) {
        if (error is ProcessingCancelledException) rethrow;
        skipped++;
      } finally {
        completed = (completed + 1).clamp(0, total * 2).toInt();
        onProgress?.call(completed, total * 2);
      }
    }
    // Non-candidate records were safely ruled out by the exact three-bin
    // lower bound, so account for them as completed without opening artifacts.
    completed = total * 2;
    onProgress?.call(completed, total * 2);
    candidates.sort((a, b) => b.match.confidence.compareTo(a.match.confidence));
    return AudioScanResult(
      matches: candidates,
      comparedCount: compared,
      skippedCount: skipped,
    );
  }

  Set<int> _landmarkBins(Uint8List bytes) {
    if (bytes.length % 8 != 0) {
      throw const FormatException('Audio fingerprint artifact has an invalid record length.');
    }
    final data = ByteData.sublistView(bytes);
    final bins = <int>{};
    for (var offset = 0; offset < bytes.length; offset += 8) {
      bins.add(data.getUint16(offset + 4, Endian.little));
    }
    return bins;
  }

  Future<List<AudioCandidate>> identifyMatches(String mediaId) async =>
      (await scanMatches(mediaId)).matches;

  /// Compares two imported media files without creating or persisting
  /// Reference Library fingerprints. Compare is an ad-hoc operation; only
  /// Audio Match is allowed to write fingerprint artifacts and catalog rows.
  Future<AudioFingerprintMatch> compare(
    String firstId,
    String secondId, {
    void Function(int progress, String label)? onProgress,
    Future<bool> Function()? shouldCancel,
  }) async {
    if (firstId == secondId) {
      throw ArgumentError('Choose two different audio files to compare.');
    }
    Future<void> checkCancellation() async {
      if (shouldCancel != null && await shouldCancel()) {
        throw const ProcessingCancelledException();
      }
    }

    onProgress?.call(0, 'Preparing comparison…');
    await checkCancellation();
    final firstMedia = await mediaLibrary.getById(firstId);
    final secondMedia = await mediaLibrary.getById(secondId);
    for (final media in [firstMedia, secondMedia]) {
      if (media == null || media.importStatus != MediaImportStatus.imported) {
        throw ArgumentError('Compare requires two imported audio/video files.');
      }
      if (media.mediaType != MediaType.audio && media.mediaType != MediaType.video) {
        throw ArgumentError('Compare supports audio files and videos with audio tracks.');
      }
      if (!await File(media.storagePath).exists()) {
        throw FileSystemException('The selected media file is missing.', media.storagePath);
      }
    }

    final decoder = const AutoAudioDecoder();
    final algorithm = const SpectralLandmarkFingerprint();
    onProgress?.call(8, 'Decoding first file…');
    await checkCancellation();
    final decodedA = await decoder.decode(firstMedia!.storagePath);
    await checkCancellation();
    onProgress?.call(28, 'Analyzing first file…');
    final outputA = await algorithm.generateCancellable(
      decodedA,
      shouldCancel: shouldCancel,
    );
    await checkCancellation();

    onProgress?.call(48, 'Decoding second file…');
    final decodedB = await decoder.decode(secondMedia!.storagePath);
    await checkCancellation();
    onProgress?.call(68, 'Analyzing second file…');
    final outputB = await algorithm.generateCancellable(
      decodedB,
      shouldCancel: shouldCancel,
    );
    await checkCancellation();

    onProgress?.call(88, 'Comparing audio…');
    final result = await _compareFingerprintBytes(
      firstId,
      secondId,
      outputA.bytes,
      outputB.bytes,
      shouldCancel: shouldCancel,
    );
    onProgress?.call(100, 'Comparison complete');
    return result;
  }

  Future<AudioFingerprintMatch> _comparePreparedFingerprints(
    String firstId,
    String secondId,
    Fingerprint a,
    Fingerprint b, {
    Uint8List? queryArtifact,
    Uint8List? referenceArtifact,
    Future<bool> Function()? shouldCancel,
  }) async {
    if (a.algorithmKey != b.algorithmKey ||
        a.algorithmVersion != b.algorithmVersion) {
      throw StateError('Fingerprints use incompatible algorithms.');
    }
    if (a.sampleRate != AutoAudioDecoder.fingerprintSampleRate ||
        b.sampleRate != AutoAudioDecoder.fingerprintSampleRate) {
      throw StateError(
        'Fingerprint audio profile is not normalized. Regenerate it with the current algorithm.',
      );
    }
    final bytesA = queryArtifact ??
        await fingerprints.readVerifiedArtifact(a, storageManager: storage);
    final bytesB = referenceArtifact ??
        await fingerprints.readVerifiedArtifact(
          b,
          storageManager: storage,
        );
    if (shouldCancel != null && await shouldCancel()) {
      throw const ProcessingCancelledException();
    }
    return _compareFingerprintBytes(
      firstId,
      secondId,
      bytesA,
      bytesB,
      shouldCancel: shouldCancel,
    );
  }

  Future<AudioFingerprintMatch> _compareFingerprintBytes(
    String firstId,
    String secondId,
    Uint8List bytesA,
    Uint8List bytesB, {
    Future<bool> Function()? shouldCancel,
  }) async {
    if (shouldCancel != null && await shouldCancel()) {
      throw const ProcessingCancelledException();
    }
    late final AudioFingerprintMatch result;
    try {
      result = await AudioFingerprintMatcher(
        sampleRate: AutoAudioDecoder.fingerprintSampleRate,
      ).compareCancellable(
        query: bytesA,
        reference: bytesB,
        shouldCancel: shouldCancel,
      );
    } on AudioFingerprintMatchCancelled {
      throw const ProcessingCancelledException();
    }
    if (shouldCancel != null && await shouldCancel()) {
      throw const ProcessingCancelledException();
    }
    await _comparisonHistory.saveComparison(
      leftId: firstId,
      rightId: secondId,
      score: result.confidence,
      matches: result.matchedLandmarks,
      offsetMs: result.offsetMs,
      algorithm: algorithmKey,
      version: algorithmVersion,
      result: {
        'queryCoverage': result.queryCoverage,
        'referenceCoverage': result.referenceCoverage,
        'queryLandmarks': result.queryLandmarks,
        'referenceLandmarks': result.referenceLandmarks,
        'matchedFrequencyBins': result.matchedFrequencyBins,
        'independentFrequencyBins': result.independentFrequencyBins,
        'matchedQueryTimestampsMs': result.matchedQueryTimestampsMs,
        'matchedReferenceTimestampsMs': result.matchedReferenceTimestampsMs,
      },
    );
    return result;
  }
}
