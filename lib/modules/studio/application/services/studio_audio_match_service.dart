import '../../domain/entities/studio_fingerprint.dart';
import '../../domain/entities/studio_media_file.dart';
import '../../engines/audio_fingerprint/studio_audio_fingerprint_engine.dart';
import '../../engines/audio_fingerprint/studio_audio_fingerprint_matcher.dart';
import '../../engines/audio_fingerprint/studio_auto_audio_decoder.dart';
import '../../engines/audio_fingerprint/studio_spectral_landmark_fingerprint.dart';
import '../../infrastructure/storage/studio_storage_manager.dart';
import 'studio_media_library_service.dart';
import 'studio_fingerprint_catalogue_service.dart';
import 'studio_comparison_history_service.dart';

class StudioAudioCandidate {
  const StudioAudioCandidate({required this.media, required this.match});
  final StudioMediaFile media;
  final StudioAudioFingerprintMatch match;
}

class StudioAudioScanResult {
  const StudioAudioScanResult({
    required this.matches,
    required this.comparedCount,
    required this.skippedCount,
  });
  final List<StudioAudioCandidate> matches;
  final int comparedCount;
  final int skippedCount;
}

class StudioAudioMatchService {
  StudioAudioMatchService({
    StudioMediaLibraryService? mediaLibrary,
    StudioFingerprintCatalogueService? fingerprints,
    StudioStorageManager? storage,
    StudioComparisonHistoryService? comparisonHistory,
  }) : mediaLibrary=mediaLibrary??StudioMediaLibraryService(),
       fingerprints=fingerprints??StudioFingerprintCatalogueService(),
       storage=storage??StudioStorageManager(),
       _comparisonHistory=comparisonHistory??StudioComparisonHistoryService();
  final StudioMediaLibraryService mediaLibrary;
  final StudioFingerprintCatalogueService fingerprints;
  final StudioStorageManager storage;
  final StudioComparisonHistoryService _comparisonHistory;
  static const algorithmKey='studio.audio.spectral-landmark';
  static const algorithmVersion='1.1.0';
  StudioAudioFingerprintEngine get _engine=>StudioAudioFingerprintEngine(
    decoder:const StudioAutoAudioDecoder(),
    algorithm:const StudioSpectralLandmarkFingerprint(),
    storageManager:storage,
    mediaLibrary:mediaLibrary,
    fingerprintCatalogue:fingerprints,
  );
  static const int scanPageSize = 100;

  /// Reads the complete audio catalogue in bounded pages. A single-page cap
  /// silently omitted older files from library-wide matching once the library
  /// grew beyond 100 items.
  Future<List<StudioMediaFile>> audioFiles() async {
    final files = <StudioMediaFile>[];
    for (final type in [StudioMediaType.audio, StudioMediaType.video]) {
      var offset = 0;
      while (true) {
        final page = await mediaLibrary.browse(
          mediaType: type,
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

  Future<StudioFingerprint?> fingerprintFor(String mediaId)=>fingerprints.getForMedia(mediaFileId:mediaId,algorithmKey:algorithmKey,algorithmVersion:algorithmVersion);
  Future<List<Map<String,Object?>>> comparisonHistory() async =>
      (await _comparisonHistory.comparisonHistory())
          .where((row) => row['algorithm_key'] == algorithmKey)
          .toList(growable: false);
  Future<StudioFingerprint> identify(
    String mediaId, {
    Future<bool> Function()? shouldCancel,
  }) => _engine.generateForMedia(mediaId, shouldCancel: shouldCancel);

  Future<StudioAudioScanResult> scanMatches(String mediaId, {void Function(int completed, int total)? onProgress}) async {
    // Reuse the current algorithm fingerprint when it already exists. This
    // keeps import-triggered scans and later manual scans from decoding the
    // same source repeatedly; identify only when the current version is absent.
    final existing = await fingerprintFor(mediaId);
    if (existing == null) await identify(mediaId);
    final candidates=<StudioAudioCandidate>[];
    var skipped=0;
    var compared=0;
    final total = ((await mediaLibrary.count(mediaType: StudioMediaType.audio)) + (await mediaLibrary.count(mediaType: StudioMediaType.video)) - 1)
        .clamp(0, 0x7fffffff).toInt();
    var completed = 0;
    var offset = 0;
    onProgress?.call(0, total);
    // Keep only one database page in memory while scanning large catalogues.
    while (true) {
      final page = await mediaLibrary.browse(
        limit: scanPageSize,
        offset: offset,
      );
      if (page.isEmpty) break;
      for (final file in page) {
        if (file.id == mediaId) continue;
        try {
          final result=await compare(mediaId,file.id);
          compared++;
          if (result.isMatch) {
            candidates.add(StudioAudioCandidate(media:file,match:result));
          }
        } catch (_) {
          // Keep scanning other items, but surface skipped files in the result.
          skipped++;
        } finally {
          completed++;
          onProgress?.call(completed, total);
        }
      }
      if (page.length < scanPageSize) break;
      offset += page.length;
    }
    candidates.sort((a,b)=>b.match.confidence.compareTo(a.match.confidence));
    return StudioAudioScanResult(matches:candidates,comparedCount:compared,skippedCount:skipped);
  }

  Future<List<StudioAudioCandidate>> identifyMatches(String mediaId) async =>
      (await scanMatches(mediaId)).matches;

  Future<StudioAudioFingerprintMatch> compare(String firstId,String secondId)async{
    final a=await identify(firstId);
    final b=await identify(secondId);
    if(a.algorithmKey!=b.algorithmKey||a.algorithmVersion!=b.algorithmVersion)throw StateError('Fingerprints use incompatible algorithms.');
    if(a.sampleRate!=StudioAutoAudioDecoder.fingerprintSampleRate||b.sampleRate!=StudioAutoAudioDecoder.fingerprintSampleRate) {
      throw StateError('Fingerprint audio profile is not normalized. Regenerate it with the current algorithm.');
    }
    final bytesA=await fingerprints.readVerifiedArtifact(a, storageManager: storage),bytesB=await fingerprints.readVerifiedArtifact(b, storageManager: storage);
    final result=StudioAudioFingerprintMatcher(sampleRate:StudioAutoAudioDecoder.fingerprintSampleRate).compare(query:bytesA,reference:bytesB);
    await _comparisonHistory.saveComparison(leftId:firstId,rightId:secondId,score:result.confidence,matches:result.matchedLandmarks,offsetMs:result.offsetMs,algorithm:a.algorithmKey,version:a.algorithmVersion,result:{'queryCoverage':result.queryCoverage,'referenceCoverage':result.referenceCoverage,'queryLandmarks':result.queryLandmarks,'referenceLandmarks':result.referenceLandmarks,'matchedQueryTimestampsMs':result.matchedQueryTimestampsMs,'matchedReferenceTimestampsMs':result.matchedReferenceTimestampsMs});
    return result;
  }
}
