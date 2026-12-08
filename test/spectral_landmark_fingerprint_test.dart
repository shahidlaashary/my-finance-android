import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/audio_fingerprint_contracts.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/spectral_landmark_fingerprint.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/wav_pcm16_stream_decoder.dart';
import 'package:my_finance/modules/space/content_id/application/services/processing_cancelled_exception.dart';

void main() {
  const algorithm = SpectralLandmarkFingerprint();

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
    final audio = DecodedAudio(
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

  test('chunked generation exactly matches full-buffer v1 output', () async {
    const sampleRate = 11025;
    const channels = 2;
    final samples = Float32List(sampleRate * 12 * channels);
    for (var frame = 0; frame < sampleRate * 12; frame++) {
      final time = frame / sampleRate;
      final value = (0.55 * math.sin(2 * math.pi * 220 * time) +
              0.25 * math.sin(2 * math.pi * 880 * time)).toDouble();
      samples[frame * channels] = value;
      samples[frame * channels + 1] = value * 0.8;
    }
    final full = DecodedAudio(
      samples: samples,
      sampleRate: sampleRate,
      channels: channels,
    );

    Stream<Float32List> chunks() async* {
      var offset = 0;
      const sizes = [778, 4094, 2048, 8190, 1538];
      var index = 0;
      while (offset < samples.length) {
        final end = math.min(offset + sizes[index % sizes.length], samples.length);
        yield Float32List.fromList(samples.sublist(offset, end));
        offset = end;
        index++;
      }
    }

    final streamed = DecodedAudioChunks(
      sampleRate: sampleRate,
      channels: channels,
      frameCount: full.frameCount,
      chunks: chunks(),
    );
    final expected = await algorithm.generate(full);
    final actual = await algorithm.generateFromChunks(streamed);

    expect(actual.bytes, expected.bytes);
    expect(actual.frameCount, expected.frameCount);
    expect(
      actual.segments.map((s) => [s.segmentIndex, s.startMs, s.endMs,
        s.dataOffsetBytes, s.dataLengthBytes, s.signatureHash]).toList(),
      expected.segments.map((s) => [s.segmentIndex, s.startMs, s.endMs,
        s.dataOffsetBytes, s.dataLengthBytes, s.signatureHash]).toList(),
    );
  });

  test('cancels fingerprint generation cooperatively between FFT frames', () async {
    final audio = DecodedAudio(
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
      throwsA(isA<ProcessingCancelledException>()),
    );
    expect(checks, 1);
  });

  test('does not emit landmarks for silent audio', () async {
    final audio = DecodedAudio(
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
    final audio = DecodedAudio(
      samples: Float32List(2047),
      sampleRate: 11025,
      channels: 1,
    );

    await expectLater(algorithm.generate(audio), throwsArgumentError);
  });
}
