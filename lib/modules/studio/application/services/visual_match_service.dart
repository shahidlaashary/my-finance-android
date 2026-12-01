import '../../domain/entities/media_file.dart';
import '../../domain/entities/fingerprint.dart';
import '../../domain/entities/video_fingerprint_match.dart';
import '../../engines/video_fingerprint/video_fingerprint_engine.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'comparison_history_service.dart';
import 'fingerprint_catalogue_service.dart';
import 'media_library_service.dart';
import 'processing_cancelled_exception.dart';

/// A video discovered during a Visual Match library scan.
class VisualMatchCandidate {
  const VisualMatchCandidate({required this.media, required this.match});
  final MediaFile media;
  final VideoFingerprintMatch match;
}
class VisualMatchScanResult {
  const VisualMatchScanResult({required this.matches, required this.comparedCount, required this.skippedCount});
  final List<VisualMatchCandidate> matches;
  final int comparedCount;
  final int skippedCount;
}
/// Application-level entry point for Visual Match workflows.
///
/// Keeps algorithm identity stable at the application boundary so UI and
/// application code do not need to reference engine implementation details.
class VisualMatchService {
  static const algorithmKey = 'studio.video.frame-dhash';
  static const algorithmVersion = '1.0.0';

  VisualMatchService({
    MediaLibraryService? mediaLibrary,
    FingerprintCatalogueService? catalogue,
    StorageManager? storage,
    ComparisonHistoryService? comparisonHistory,
  })  : mediaLibrary = mediaLibrary ?? MediaLibraryService(),
        catalogue = catalogue ?? FingerprintCatalogueService(),
        storage = storage ?? StorageManager(),
        comparisonHistory = comparisonHistory ?? ComparisonHistoryService();

  final MediaLibraryService mediaLibrary;
  final FingerprintCatalogueService catalogue;
  final StorageManager storage;
  final ComparisonHistoryService comparisonHistory;

  // Keep the bounded verified-artifact cache alive for the lifetime of
  // this service so consecutive scans can reuse trusted library artifacts.
  late final VideoFingerprintEngine _videoEngine = VideoFingerprintEngine(
        storage: storage,
        media: mediaLibrary,
        catalogue: catalogue,
      );

  VideoFingerprintEngine get _engine => _videoEngine;

  static const int scanPageSize = 100;

  /// Reads all videos in bounded pages rather than silently truncating the
  /// visual scan at the repository's former 500-item ceiling.
  Future<List<MediaFile>> videos() async {
    final files = <MediaFile>[];
    var offset = 0;
    while (true) {
      final page = await mediaLibrary.browse(
        mediaType: MediaType.video,
        importStatus: MediaImportStatus.imported,
        limit: scanPageSize,
        offset: offset,
      );
      files.addAll(page);
      if (page.length < scanPageSize) break;
      offset += page.length;
    }
    return files;
  }

  Future<Fingerprint> fingerprint(
    String id, {
    Future<bool> Function()? shouldCancel,
  }) => _engine.generate(id, shouldCancel: shouldCancel);

  Future<VisualMatchScanResult> scanMatches(String queryId, {void Function(int completed, int total)? onProgress, Future<bool> Function()? shouldCancel}) async {
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    final query = await mediaLibrary.getById(queryId);
    if (query == null ||
        query.mediaType != MediaType.video ||
        query.importStatus != MediaImportStatus.imported) {
      throw ArgumentError('Selected video is not in the Studio library.');
    }
    final total = ((await mediaLibrary.count(
      mediaType: MediaType.video,
      importStatus: MediaImportStatus.imported,
    )) - 1)
        .clamp(0, 0x7fffffff)
        .toInt();
    final engine = _engine;
    final queryFingerprint = await engine.generate(
      queryId,
      shouldCancel: shouldCancel,
    );
    final matches = <VisualMatchCandidate>[];
    var compared = 0, skipped = 0;
    var offset = 0;
    onProgress?.call(0, total);
    // Process one database page at a time instead of retaining the entire
    // video library and a second references list during a long scan.
    while (true) {
      if (shouldCancel != null && await shouldCancel()) {
        throw const ProcessingCancelledException();
      }
      final page = await mediaLibrary.browse(
        mediaType: MediaType.video,
        importStatus: MediaImportStatus.imported,
        limit: scanPageSize,
        offset: offset,
      );
      if (page.isEmpty) break;
      for (final reference in page) {
        if (reference.id == queryId) continue;
        if (shouldCancel != null && await shouldCancel()) {
          throw const ProcessingCancelledException();
        }
        try {
          final referenceFingerprint = await engine.generate(
            reference.id,
            shouldCancel: shouldCancel,
          );
          final result = await engine.comparePrepared(
            queryFingerprint,
            referenceFingerprint,
            shouldCancel: shouldCancel,
          );
          if (shouldCancel != null && await shouldCancel()) {
            throw const ProcessingCancelledException();
          }
          await _saveComparison(queryId, reference.id, result);
          compared++;
          if (result.isMatch) {
            matches.add(VisualMatchCandidate(media: reference, match: result));
          }
        } catch (error) {
          if (error is ProcessingCancelledException) rethrow;
          skipped++;
        } finally {
          onProgress?.call(compared + skipped, total);
        }
      }
      if (page.length < scanPageSize) break;
      offset += page.length;
    }
    matches.sort((a, b) => b.match.confidence.compareTo(a.match.confidence));
    return VisualMatchScanResult(matches: matches, comparedCount: compared, skippedCount: skipped);
  }

  Future<VideoFingerprintMatch> compare(String first, String second, {Future<bool> Function()? shouldCancel}) async {
    final result = await _engine.compare(first, second, shouldCancel: shouldCancel);
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    await _saveComparison(first, second, result);
    return result;
  }

  Future<void> _saveComparison(
    String first,
    String second,
    VideoFingerprintMatch result,
  ) =>
      comparisonHistory.saveComparison(
        leftId: first,
        rightId: second,
        score: result.confidence,
        matches: result.matches,
        offsetMs: result.offsetMs,
        algorithm: algorithmKey,
        version: algorithmVersion,
        result: {
          'queryFrames': result.queryFrames,
          'referenceFrames': result.referenceFrames,
          'matchedQueryTimestampsMs': result.matchedQueryTimestampsMs,
          'matchedReferenceTimestampsMs': result.matchedReferenceTimestampsMs,
        },
      );

  Future<List<Map<String, Object?>>> history() async =>
      (await comparisonHistory.comparisonHistory())
          .where((row) => row['algorithm_key'] == algorithmKey)
          .toList(growable: false);
}
