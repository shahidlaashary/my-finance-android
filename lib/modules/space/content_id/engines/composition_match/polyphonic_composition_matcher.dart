import 'dart:math' as math;

/// Compares simultaneous-note activity over time. Pitch-class rotation makes
/// the comparison tolerant of transposition; DTW allows timing variation.
class PolyphonicCompositionMatcher {
  const PolyphonicCompositionMatcher();
  static const int frameCount = 128;

  Map<String, double> compare({
    required List<Map<String, Object?>> leftEvents,
    required int leftDurationMs,
    required List<Map<String, Object?>> rightEvents,
    required int rightDurationMs,
  }) {
    final left = _frames(leftEvents, leftDurationMs);
    final right = _frames(rightEvents, rightDurationMs);
    if (left.every((frame) => frame.isEmpty) || right.every((frame) => frame.isEmpty)) {
      return {'polyphonicNoteSimilarity': 0, 'bestTranspositionSemitones': 0, 'matchedTimeFrames': 0};
    }
    var bestScore = 0.0;
    var bestShift = 0;
    for (var shift = 0; shift < 12; shift++) {
      final score = _dtwSimilarity(left, right, shift);
      if (score > bestScore) {
        bestScore = score;
        bestShift = shift;
      }
    }
    return {
      'polyphonicNoteSimilarity': bestScore.clamp(0, 1).toDouble(),
      'bestTranspositionSemitones': (bestShift > 6 ? bestShift - 12 : bestShift).toDouble(),
      'matchedTimeFrames': frameCount.toDouble(),
    };
  }

  List<Set<int>> _frames(List<Map<String, Object?>> events, int durationMs) {
    final frames = List<Set<int>>.generate(frameCount, (_) => <int>{});
    if (durationMs <= 0) return frames;
    for (final event in events) {
      final start = (event['startMs'] as num?)?.toDouble() ?? 0;
      final end = (event['endMs'] as num?)?.toDouble() ?? 0;
      final pitch = (event['pitch'] as num?)?.toInt();
      if (pitch == null || end <= start) continue;
      final first = ((start / durationMs) * frameCount).floor().clamp(0, frameCount - 1).toInt();
      final last = ((end / durationMs) * frameCount).ceil().clamp(0, frameCount).toInt();
      for (var index = first; index < last; index++) {
        frames[index].add(pitch % 12);
      }
    }
    return frames;
  }

  double _dtwSimilarity(List<Set<int>> left, List<Set<int>> right, int transposition) {
    final rows = left.length;
    final columns = right.length;
    final costs = List<List<double>>.generate(
      rows + 1, (_) => List<double>.filled(columns + 1, double.infinity),
    );
    costs[0][0] = 0;
    for (var i = 1; i <= rows; i++) {
      for (var j = 1; j <= columns; j++) {
        final local = _distance(left[i - 1], right[j - 1], transposition);
        costs[i][j] = local + math.min(
          costs[i - 1][j - 1],
          math.min(costs[i - 1][j], costs[i][j - 1]),
        );
      }
    }
    return 1 - (costs[rows][columns] / math.max(rows, columns));
  }

  double _distance(Set<int> left, Set<int> right, int shift) {
    if (left.isEmpty && right.isEmpty) return 0;
    final shifted = right.map((pitch) => (pitch + shift) % 12).toSet();
    final intersection = left.intersection(shifted).length;
    final union = left.union(shifted).length;
    return union == 0 ? 0 : 1 - intersection / union;
  }
}
