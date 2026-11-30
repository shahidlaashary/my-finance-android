import 'dart:math';

import '../../domain/entities/video_fingerprint_match.dart';

/// Compares sampled video-frame signatures while allowing small sampling drift.
class VideoFingerprintMatcher {
  const VideoFingerprintMatcher({
    this.maxHammingDistance = 8,
    this.offsetToleranceMs = 1000,
  }) : assert(maxHammingDistance >= 0 && maxHammingDistance <= 64),
       assert(offsetToleranceMs > 0);

  final int maxHammingDistance;
  final int offsetToleranceMs;

  VideoFingerprintMatch compare({
    required List<VideoFrameSignature> query,
    required List<VideoFrameSignature> reference,
  }) {
    if (query.isEmpty || reference.isEmpty) {
      return const VideoFingerprintMatch(
        matches: 0, queryFrames: 0, referenceFrames: 0,
        confidence: 0, offsetMs: 0,
        matchedQueryTimestampsMs: const [],
        matchedReferenceTimestampsMs: const [],
      );
    }

    final queryFrequency = _frequencies(query);
    final referenceFrequency = _frequencies(reference);
    // Repeated low-information frames are common in fades, title cards and
    // static shots. Suppress them even in short clips so three identical
    // frames cannot independently create a positive match.
    final queryCommonLimit = max(2, query.length ~/ 3);
    final referenceCommonLimit = max(2, reference.length ~/ 3);
    final buckets = <int, List<_FramePair>>{};

    final candidateIndex = _buildCandidateIndex(
      reference,
      referenceFrequency,
      referenceCommonLimit,
    );
    for (var qi = 0; qi < query.length; qi++) {
      final q = query[qi];
      if ((queryFrequency[q.hash] ?? 0) > queryCommonLimit) continue;
      final candidateIndices = _candidateReferenceIndices(q.hash, candidateIndex, reference.length);
      for (final ri in candidateIndices) {
        final r = reference[ri];
        if ((referenceFrequency[r.hash] ?? 0) > referenceCommonLimit) {
          continue;
        }
        final distance = _distance(q.hash, r.hash);
        if (distance > maxHammingDistance) continue;
        final offset = r.timeMs - q.timeMs;
        final bucket = (offset / offsetToleranceMs).round();
        buckets.putIfAbsent(bucket, () => <_FramePair>[]).add(
          _FramePair(qi, ri, offset, distance),
        );
      }
    }

    List<_FramePair> best = const [];
    var bestOffset = 0;
    for (final bucket in buckets.keys) {
      final centerOffset = bucket * offsetToleranceMs;
      final candidates = <_FramePair>[
        ...?buckets[bucket - 1],
        ...?buckets[bucket],
        ...?buckets[bucket + 1],
      ].where((pair) =>
          (pair.offsetMs - centerOffset).abs() <= offsetToleranceMs).toList();
      candidates.sort((a, b) => a.distance.compareTo(b.distance));
      final usedQuery = <int>{};
      final usedReference = <int>{};
      final selected = <_FramePair>[];
      for (final pair in candidates) {
        if (usedQuery.contains(pair.queryIndex) ||
            usedReference.contains(pair.referenceIndex)) {
          continue;
        }
        usedQuery.add(pair.queryIndex);
        usedReference.add(pair.referenceIndex);
        selected.add(pair);
      }
      final ordered = _longestOrderedSequence(selected);
      if (ordered.length > best.length) {
        best = ordered;
        if (ordered.isNotEmpty) {
          final offsets = ordered.map((p) => p.offsetMs).toList()..sort();
          bestOffset = offsets[offsets.length ~/ 2];
        }
      }
    }

    final denominator = min(query.length, reference.length);
    final confidence = denominator == 0 ? 0.0 : best.length / denominator;
    return VideoFingerprintMatch(
      matches: best.length,
      queryFrames: query.length,
      referenceFrames: reference.length,
      confidence: confidence.clamp(0.0, 1.0).toDouble(),
      offsetMs: bestOffset,
      matchedQueryTimestampsMs: best.map((pair) => query[pair.queryIndex].timeMs).toList(growable: false),
      matchedReferenceTimestampsMs: best.map((pair) => reference[pair.referenceIndex].timeMs).toList(growable: false),
    );
  }

  /// Builds an exact Hamming-radius candidate index. With d + 1 disjoint
  /// bit bands, any two 64-bit hashes within Hamming distance d must share at
  /// least one complete band (pigeonhole principle). Exact distance checking
  /// remains the final authority, so this only removes impossible candidates.
  List<Map<int, List<int>>> _buildCandidateIndex(
    List<VideoFrameSignature> reference,
    Map<int, int> referenceFrequency,
    int commonLimit,
  ) {
    if (maxHammingDistance == 64) return const [];
    final bandCount = maxHammingDistance + 1;
    final baseWidth = 64 ~/ bandCount;
    final extraBits = 64 % bandCount;
    final indexes = List.generate(
      bandCount,
      (_) => <int, List<int>>{},
      growable: false,
    );
    for (var referenceIndex = 0;
        referenceIndex < reference.length;
        referenceIndex++) {
      final hash = reference[referenceIndex].hash;
      if ((referenceFrequency[hash] ?? 0) > commonLimit) continue;
      var shift = 0;
      for (var band = 0; band < bandCount; band++) {
        final width = baseWidth + (band < extraBits ? 1 : 0);
        final mask = width == 64 ? -1 : (1 << width) - 1;
        final signature = (hash >> shift) & mask;
        indexes[band]
            .putIfAbsent(signature, () => <int>[])
            .add(referenceIndex);
        shift += width;
      }
    }
    return indexes;
  }

  List<int> _candidateReferenceIndices(
    int hash,
    List<Map<int, List<int>>> indexes,
    int referenceLength,
  ) {
    // A threshold of 64 accepts every possible 64-bit hash pair.
    if (indexes.isEmpty) {
      return List<int>.generate(
        referenceLength,
        (index) => index,
        growable: false,
      );
    }
    final candidates = <int>{};
    var shift = 0;
    final bandCount = indexes.length;
    final baseWidth = 64 ~/ bandCount;
    final extraBits = 64 % bandCount;
    for (var band = 0; band < bandCount; band++) {
      final width = baseWidth + (band < extraBits ? 1 : 0);
      final mask = width == 64 ? -1 : (1 << width) - 1;
      final signature = (hash >> shift) & mask;
      candidates.addAll(indexes[band][signature] ?? const <int>[]);
      shift += width;
    }
    final ordered = candidates.toList()..sort();
    return ordered;
  }

  Map<int, int> _frequencies(List<VideoFrameSignature> frames) {
    final result = <int, int>{};
    for (final frame in frames) {
      result.update(frame.hash, (count) => count + 1, ifAbsent: () => 1);
    }
    return result;
  }

  List<_FramePair> _longestOrderedSequence(List<_FramePair> pairs) {
    if (pairs.isEmpty) return const [];
    pairs.sort((a, b) {\n      final queryOrder = a.queryIndex.compareTo(b.queryIndex);\n      return queryOrder != 0\n          ? queryOrder\n          : a.referenceIndex.compareTo(b.referenceIndex);\n    });

    // Fenwick tree stores the best predecessor ending before each reference
    // index. Ties deliberately keep the earliest pair index, matching the
    // previous quadratic DP's first-predecessor and first-best-endpoint rules.
    final sortedReferenceIndices = pairs
        .map((pair) => pair.referenceIndex)
        .toList()
      ..sort();
    final referenceRanks = <int, int>{
      for (var i = 0; i < sortedReferenceIndices.length; i++)
        sortedReferenceIndices[i]: i,
    };
    final tree = List<int>.filled(pairs.length + 1, -1);
    final lengths = List<int>.filled(pairs.length, 1);
    final previous = List<int>.filled(pairs.length, -1);

    bool isBetter(int candidate, int current) {
      if (candidate < 0) return false;
      if (current < 0) return true;
      if (lengths[candidate] != lengths[current]) {
        return lengths[candidate] > lengths[current];
      }
      return candidate < current;
    }

    int bestBefore(int referenceIndex) {
      var best = -1;
      for (var cursor = referenceIndex; cursor > 0; cursor -= cursor & -cursor) {
        final candidate = tree[cursor];
        if (isBetter(candidate, best)) best = candidate;
      }
      return best;
    }

    void record(int referenceIndex, int pairIndex) {
      for (var cursor = referenceIndex + 1;
          cursor < tree.length;
          cursor += cursor & -cursor) {
        if (isBetter(pairIndex, tree[cursor])) tree[cursor] = pairIndex;
      }
    }

    var bestIndex = 0;
    var groupStart = 0;
    while (groupStart < pairs.length) {
      var groupEnd = groupStart + 1;
      while (groupEnd < pairs.length &&
          pairs[groupEnd].queryIndex == pairs[groupStart].queryIndex) {
        groupEnd++;
      }

      // Calculate every predecessor against earlier query frames only.
      // Delaying Fenwick updates until the whole query-frame group is done
      // prevents two reference candidates for one query frame from chaining.
      for (var i = groupStart; i < groupEnd; i++) {
        final referenceRank = referenceRanks[pairs[i].referenceIndex]!;
        final predecessor = bestBefore(referenceRank);
        if (predecessor >= 0) {
          lengths[i] = lengths[predecessor] + 1;
          previous[i] = predecessor;
        }
      }
      for (var i = groupStart; i < groupEnd; i++) {
        final referenceRank = referenceRanks[pairs[i].referenceIndex]!;
        record(referenceRank, i);
        if (lengths[i] > lengths[bestIndex]) bestIndex = i;
      }
      groupStart = groupEnd;
    }

    final result = <_FramePair>[];
    for (var index = bestIndex; index >= 0; index = previous[index]) {
      result.add(pairs[index]);
      if (previous[index] == -1) break;
    }
    return result.reversed.toList();
  }

  int _distance(int a, int b) {
    // Hashes are unsigned 64-bit dHash values stored in Dart's signed int.
    // A negative XOR value has leading one bits, so repeatedly clearing the
    // lowest set bit is not guaranteed to reach zero. Count exactly 64 bits.
    final value = a ^ b;
    var count = 0;
    for (var bit = 0; bit < 64; bit++) {
      if (((value >> bit) & 1) != 0) count++;
    }
    return count;
  }
}

class VideoFrameSignature {
  const VideoFrameSignature({required this.timeMs, required this.hash});
  final int timeMs;
  final int hash;
}

class _FramePair {
  const _FramePair(this.queryIndex, this.referenceIndex, this.offsetMs, this.distance);
  final int queryIndex;
  final int referenceIndex;
  final int offsetMs;
  final int distance;
}
