import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/engines/composition_match/polyphonic_composition_matcher.dart';

void main() {
  const matcher = PolyphonicCompositionMatcher();

  test('recognizes simultaneous polyphonic notes across transposition', () {
    final source = <Map<String, Object?>>[
      {'startMs': 0, 'endMs': 500, 'pitch': 60, 'confidence': 0.9},
      {'startMs': 0, 'endMs': 500, 'pitch': 64, 'confidence': 0.9},
      {'startMs': 0, 'endMs': 500, 'pitch': 67, 'confidence': 0.9},
      {'startMs': 500, 'endMs': 1000, 'pitch': 62, 'confidence': 0.9},
      {'startMs': 500, 'endMs': 1000, 'pitch': 65, 'confidence': 0.9},
      {'startMs': 500, 'endMs': 1000, 'pitch': 69, 'confidence': 0.9},
    ];
    final transposed = source.map((event) => {
      ...event,
      'pitch': (event['pitch'] as int) + 2,
    }).toList();
    final result = matcher.compare(
      leftEvents: source,
      leftDurationMs: 1000,
      rightEvents: transposed,
      rightDurationMs: 1000,
    );
    expect(result['polyphonicNoteSimilarity'], 1);
    expect(result['bestTranspositionSemitones'], -2);
  });

  test('does not report a match when one side has no detected notes', () {
    final result = matcher.compare(
      leftEvents: const [],
      leftDurationMs: 1000,
      rightEvents: const [
        {'startMs': 0, 'endMs': 900, 'pitch': 60},
      ],
      rightDurationMs: 1000,
    );
    expect(result['polyphonicNoteSimilarity'], 0);
  });
}
