import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/engines/video_fingerprint/studio_video_fingerprint_engine.dart';

void main() {
  group('StudioVideoFingerprintEngine.sampleTimestamps', () {
    test('does not sample at the exact end of a duration divisible by interval', () {
      expect(
        StudioVideoFingerprintEngine.sampleTimestamps(durationMs: 4000),
        [0, 2000],
      );
    });

    test('keeps the final sample strictly before a non-divisible duration', () {
      expect(
        StudioVideoFingerprintEngine.sampleTimestamps(durationMs: 5000),
        [0, 2000, 4000],
      );
    });

    test('limits long videos to the configured maximum frame count', () {
      final timestamps = StudioVideoFingerprintEngine.sampleTimestamps(
        durationMs: 60 * 60 * 1000,
        maxFrames: 30,
      );
      expect(timestamps, hasLength(30));
      expect(timestamps.last, lessThan(60 * 60 * 1000));
    });

    test('uses one initial sample when duration is unavailable', () {
      expect(
        StudioVideoFingerprintEngine.sampleTimestamps(durationMs: 0),
        [0],
      );
    });

    test('rejects invalid sampling configuration', () {
      expect(
        () => StudioVideoFingerprintEngine.sampleTimestamps(
          durationMs: 10000,
          sampleIntervalMs: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
