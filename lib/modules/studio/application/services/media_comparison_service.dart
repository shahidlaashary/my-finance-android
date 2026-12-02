import 'dart:math';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import '../../domain/entities/media_file.dart';
import '../../domain/entities/audio_fingerprint_identity.dart';
import '../../domain/entities/video_fingerprint_match.dart';
import '../../engines/audio_fingerprint/audio_fingerprint_matcher.dart';
import '../../engines/audio_fingerprint/auto_audio_decoder.dart';
import '../../engines/video_fingerprint/video_fingerprint_matcher.dart';
import 'audio_match_service.dart';
import 'comparison_history_service.dart';
import 'processing_cancelled_exception.dart';

class MediaComparisonResult {
  const MediaComparisonResult({required this.mediaType, required this.score, required this.matches, required this.offsetMs, required this.details});
  final MediaType mediaType;
  final double score;
  final int matches;
  final int offsetMs;
  final Map<String, Object?> details;
}

/// Ad-hoc comparisons. Audio, video frames and image hashes are calculated in
/// memory; this service never creates fingerprint files, catalogue rows,
/// segments or indexes. Only the shared comparison-history row is persisted.
class MediaComparisonService {
  MediaComparisonService({AudioMatchService? audio, ComparisonHistoryService? history})
      : _audio = audio ?? AudioMatchService(),
        _history = history ?? ComparisonHistoryService();

  final AudioMatchService _audio;
  final ComparisonHistoryService _history;

  static const imageAlgorithm = 'studio.image.dhash';
  static const videoAlgorithm = 'studio.video.frame-dhash';

  Future<MediaComparisonResult> compare(MediaFile first, MediaFile second, {Future<bool> Function()? shouldCancel, void Function(int, String)? onProgress}) async {
    if (first.id == second.id || first.mediaType != second.mediaType) {
      throw ArgumentError('Choose two different files of the same media type.');
    }
    for (final file in [first, second]) {
      if (file.importStatus != MediaImportStatus.imported || !await File(file.storagePath).exists()) {
        throw FileSystemException('Selected media file is missing or not imported.', file.storagePath);
      }
    }
    Future<void> check() async {
      if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    }
    if (first.mediaType == MediaType.audio) {
      final result = await _audio.compare(first.id, second.id, shouldCancel: shouldCancel, onProgress: onProgress);
      return MediaComparisonResult(mediaType: MediaType.audio, score: result.confidence, matches: result.matchedLandmarks, offsetMs: result.offsetMs, details: {
        'queryCoverage': result.queryCoverage,
        'referenceCoverage': result.referenceCoverage,
        'queryLandmarks': result.queryLandmarks,
        'referenceLandmarks': result.referenceLandmarks,
        'matchedFrequencyBins': result.matchedFrequencyBins,
        'independentFrequencyBins': result.independentFrequencyBins,
        'matchedQueryTimestampsMs': result.matchedQueryTimestampsMs,
        'matchedReferenceTimestampsMs': result.matchedReferenceTimestampsMs,
      });
    }
    if (first.mediaType == MediaType.image) {
      onProgress?.call(5, 'Decoding first image…');
      final a = await _imageHash(first.storagePath);
      await check();
      onProgress?.call(48, 'Decoding second image…');
      final b = await _imageHash(second.storagePath);
      await check();
      final distance = _hamming(a, b);
      final score = (1 - distance / 64).clamp(0.0, 1.0).toDouble();
      final matches = 64 - distance;
      await _history.saveComparison(leftId: first.id, rightId: second.id, score: score, matches: matches, offsetMs: 0, algorithm: imageAlgorithm, version: '1.0.0', result: {'hashBits': 64, 'hammingDistance': distance, 'similarBits': matches});
      onProgress?.call(100, 'Image comparison complete');
      return MediaComparisonResult(mediaType: MediaType.image, score: score, matches: matches, offsetMs: 0, details: {'hammingDistance': distance, 'hashBits': 64});
    }
    final a = await _videoFrames(first.storagePath, shouldCancel: shouldCancel, onProgress: (p, s) => onProgress?.call((p * .48).round(), 'First video: $s'));
    final b = await _videoFrames(second.storagePath, shouldCancel: shouldCancel, onProgress: (p, s) => onProgress?.call(48 + (p * .48).round(), 'Second video: $s'));
    await check();
    final result = const VideoFingerprintMatcher().compare(query: a, reference: b);
    await _history.saveComparison(leftId: first.id, rightId: second.id, score: result.confidence, matches: result.matches, offsetMs: result.offsetMs, algorithm: videoAlgorithm, version: '1.0.0', result: {
      'queryFrames': result.queryFrames,
      'referenceFrames': result.referenceFrames,
      'matchedQueryTimestampsMs': result.matchedQueryTimestampsMs,
      'matchedReferenceTimestampsMs': result.matchedReferenceTimestampsMs,
    });
    onProgress?.call(100, 'Video comparison complete');
    return MediaComparisonResult(mediaType: MediaType.video, score: result.confidence, matches: result.matches, offsetMs: result.offsetMs, details: {
      'queryFrames': result.queryFrames,
      'referenceFrames': result.referenceFrames,
      'matchedQueryTimestampsMs': result.matchedQueryTimestampsMs,
      'matchedReferenceTimestampsMs': result.matchedReferenceTimestampsMs,
    });
  }

  Future<int> _imageHash(String path) async {
    final bytes = await File(path).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw const FormatException('Image format is not supported. Use JPEG, PNG, WebP, GIF or BMP.');
    return _dHash(decoded);
  }

  Future<List<VideoFrameSignature>> _videoFrames(String path, {Future<bool> Function()? shouldCancel, void Function(int, String)? onProgress}) async {
    final controller = VideoPlayerController.file(File(path));
    var duration = 0;
    try {
      await controller.initialize();
      duration = controller.value.duration.inMilliseconds;
    } finally {
      await controller.dispose();
    }
    if (duration <= 0) throw StateError('Could not read video duration.');
    const maxFrames = 300;
    final interval = max(2000, (duration / maxFrames).ceil());
    final count = min(maxFrames, (duration + interval - 1) ~/ interval);
    final frames = <VideoFrameSignature>[];
    for (var i = 0; i < count; i++) {
      if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
      final timestamp = i * interval;
      onProgress?.call(i + 1, 'Sampling frame ${i + 1} of $count');
      try {
        final data = await VideoThumbnail.thumbnailData(video: path, imageFormat: ImageFormat.JPEG, maxWidth: 144, timeMs: timestamp, quality: 70);
        if (data == null || data.isEmpty) continue;
        final decoded = img.decodeImage(data);
        if (decoded != null) frames.add(VideoFrameSignature(timeMs: timestamp, hash: _dHash(decoded)));
      } catch (_) {
        // Skip unreadable frames; require enough usable evidence below.
      }
    }
    if (frames.length < 3) throw StateError('At least three readable video frames are required for comparison.');
    return frames;
  }

  int _dHash(img.Image image) {
    final small = img.copyResize(image, width: 9, height: 8);
    var hash = 0;
    var bit = 0;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final a = small.getPixel(x, y);
        final b = small.getPixel(x + 1, y);
        final la = .299 * a.r.toDouble() + .587 * a.g.toDouble() + .114 * a.b.toDouble();
        final lb = .299 * b.r.toDouble() + .587 * b.g.toDouble() + .114 * b.b.toDouble();
        if (la > lb) hash |= (1 << bit);
        bit++;
      }
    }
    return hash;
  }

  int _hamming(int a, int b) {
    final value = a ^ b;
    var count = 0;
    for (var bit = 0; bit < 64; bit++) {
      if (((value >> bit) & 1) != 0) count++;
    }
    return count;
  }
}
