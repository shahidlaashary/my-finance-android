import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/engines/audio_fingerprint/studio_audio_fingerprint_contracts.dart';
import 'package:my_finance/modules/studio/engines/audio_fingerprint/studio_spectral_landmark_fingerprint.dart';
import 'package:my_finance/modules/studio/application/services/studio_processing_cancelled_exception.dart';

void main() {
  const algorithm = StudioSpectralLandmarkFingerprint();

  test('produces deterministic compact landmarks for a multi-segment signal', () async {
    const sampleRate = 11025;
    const durationSeconds = 25;
    final samples = Float32List(sampleRate * durationSeconds);
    for (var i = 0; i < samples.length; i++) {
      final time = i / sampleRate;
      samples[i] = (0.55 * math.sin(2 * math.pi * 220 * time) +
              0.25 * math.sin(2 * math.pi * 880 * time))
          .toDouble();
    }
    final audio = StudioDecodedAudio(
      samples: samples,
      sampleRate: sampleRate,
      channels: 1,
    );

    final first = await algorithm.generate(audio);
    final second = await algorithm.generate(audio);

    expect(first.bytes, isNotEmpty);
    expect(first.bytes.length % 8, 0);
    expect(first.frameCount, 1 + (samples.length - 2048) ~/ 1024);
    expect(first.bytes, second.bytes);
    expect(first.segments, hasLength(3));
    expect(first.segments.map((segment) => segment.segmentIndex), [0, 1, 2]);
    expect(first.segments.first.startMs, 0);
    expect(first.segments.last.endMs, 25000);
    for (var i = 0; i < first.segments.length; i++) {
      final segment = first.segments[i];
      expect(segment.dataLengthBytes, greaterThan(0));
      expect(segment.dataOffsetBytes + segment.dataLengthBytes,
          lessThanOrEqualTo(first.bytes.length));
      if (i > 0) {
        expect(segment.startMs, greaterThanOrEqualTo(first.segments[i - 1].startMs));
      }
    }
  });

  test('cancels fingerprint generation cooperatively between FFT frames', () async {
    final audio = StudioDecodedAudio(
      samples: Float32List(11025 * 3),
      sampleRate: 11025,
      channels: 1,
    );
    var checks = 0;
    await expectLater(
      algorithm.generateCancellable(audio, shouldCancel: () async {
        checks++;
        return true;
      }),
      throwsA(isA<StudioProcessingCancelledException>()),
    );
    expect(checks, 1);
  });

  test('does not emit landmarks for silent audio', () async {
    final audio = StudioDecodedAudio(
      samples: Float32List(11025 * 2),
      sampleRate: 11025,
      channels: 1,
    );

    final output = await algorithm.generate(audio);

    expect(output.bytes, isEmpty);
    expect(output.frameCount, greaterThan(0));
    expect(output.segments, isEmpty);
  });

  test('rejects clips shorter than one FFT analysis frame', () async {
    final audio = StudioDecodedAudio(
      samples: Float32List(2047),
      sampleRate: 11025,
      channels: 1,
    );

    await expectLater(algorithm.generate(audio), throwsArgumentError);
  });
}
