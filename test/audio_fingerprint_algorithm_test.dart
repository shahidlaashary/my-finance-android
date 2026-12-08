import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/audio_fingerprint_contracts.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/spectral_landmark_fingerprint.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/wav_pcm16_decoder.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/wav_pcm16_stream_decoder.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/pcm_normalizer.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studio-wav-decoder-');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test('decodes PCM16 mono WAV into normalized samples', () async {
    final file = File('${directory.path}/tone.wav');
    await file.writeAsBytes(_wavPcm16(
      sampleRate: 11025,
      channels: 1,
      samples: _tone(11025, 440),
    ));

    final decoded = await const WavPcm16Decoder().decode(file.path);

    expect(decoded.sampleRate, 11025);
    expect(decoded.channels, 1);
    expect(decoded.frameCount, 11025);
    expect(decoded.durationMs, 1000);
    expect(decoded.samples.first, closeTo(0, 0.0001));
    expect(decoded.samples.any((sample) => sample.abs() > 0.5), isTrue);
  });

  test('streams PCM16 WAV in bounded chunks with correct metadata', () async {
    final file = File('${directory.path}/stream.wav');
    final sourceSamples = _tone(50000, 440);
    await file.writeAsBytes(_wavPcm16(
      sampleRate: 11025,
      channels: 1,
      samples: sourceSamples,
    ));

    final decoded = await const WavPcm16StreamDecoder(
      chunkFrames: 2048,
    ).open(file.path);
    final actual = <double>[];
    var chunkCount = 0;
    await for (final chunk in decoded.chunks) {
      chunkCount++;
      expect(chunk.length, lessThanOrEqualTo(2048));
      actual.addAll(chunk);
    }

    expect(decoded.sampleRate, 11025);
    expect(decoded.channels, 1);
    expect(decoded.frameCount, sourceSamples.length);
    expect(decoded.durationMs, 4535);
    expect(chunkCount, greaterThan(1));
    expect(actual, hasLength(sourceSamples.length));
    expect(actual.first, closeTo(sourceSamples.first, 0.0001));
  });

  test('streams raw native PCM16 file and deletes it after normalized chunks finish', () async {
    const sourceRate = 8000;
    const channels = 2;
    final samples = <double>[];
    for (var frame = 0; frame < sourceRate; frame++) {
      final t = frame / sourceRate;
      samples
        ..add(0.5 * math.sin(2 * math.pi * 440 * t))
        ..add(0.25 * math.sin(2 * math.pi * 660 * t));
    }
    final wavBytes = _wavPcm16(sampleRate: sourceRate, channels: channels, samples: samples);
    final rawFile = File('${directory.path}/native-pcm.raw');
    await rawFile.writeAsBytes(wavBytes.sublist(44));
    final rawBytes = ByteData.sublistView(wavBytes, 44);
    final decodedSource = Float32List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      decodedSource[i] = rawBytes.getInt16(i * 2, Endian.little) / 32768.0;
    }
    final expected = const PcmNormalizer().normalizeInterleaved(
      decodedSource,
      sourceSampleRate: sourceRate,
      channels: channels,
    );
    final decoded = await const WavPcm16StreamDecoder(chunkFrames: 512).openRawPcmFile(
      rawFile.path,
      sampleRate: sourceRate,
      channels: channels,
      sourceFrameCount: sourceRate,
    );
    final actual = <double>[];
    await for (final chunk in decoded.chunks) {
      expect(chunk.length, lessThanOrEqualTo(512));
      actual.addAll(chunk);
    }
    expect(decoded.sampleRate, 11025);
    expect(decoded.channels, 1);
    expect(actual, hasLength(expected.length));
    for (var i = 0; i < expected.length; i++) {
      expect(actual[i], closeTo(expected[i], 1e-6), reason: 'normalized sample $i');
    }
    expect(await rawFile.exists(), isFalse);
  });

  test('explicitly disposes native PCM scratch file when stream is not consumed', () async {
    final file = File('${directory.path}/native-unconsumed.raw');
    await file.writeAsBytes(Uint8List(4096));
    final decoded = await const WavPcm16StreamDecoder().openRawPcmFile(
      file.path,
      sampleRate: 11025,
      channels: 1,
      sourceFrameCount: 2048,
    );
    await decoded.dispose();
    expect(await file.exists(), isFalse);
  });

  test('rejects unsupported non-WAV input', () async {
    final file = File('${directory.path}/not-a-wave.bin');
    await file.writeAsBytes([1, 2, 3, 4, 5]);

    await expectLater(
      const WavPcm16Decoder().decode(file.path),
      throwsFormatException,
    );
  });

  test('generates deterministic spectral landmarks and time segments', () async {
    final decoder = const WavPcm16Decoder();
    final file = File('${directory.path}/tone.wav');
    await file.writeAsBytes(_wavPcm16(
      sampleRate: 11025,
      channels: 1,
      samples: _tone(22050, 440),
    ));
    final decoded = await decoder.decode(file.path);
    const algorithm = SpectralLandmarkFingerprint(segmentDurationMs: 1000);
    expect(algorithm.algorithmVersion, '1.0.0');

    final first = await algorithm.generate(decoded);
    final second = await algorithm.generate(decoded);

    expect(first.bytes, isNotEmpty);
    expect(first.frameCount, greaterThan(0));
    expect(first.bytes, orderedEquals(second.bytes));
    expect(first.segments, hasLength(2));
    expect(first.segments.first.startMs, 0);
    expect(first.segments.last.endMs, decoded.durationMs);
    expect(first.segments.every((segment) => segment.signatureHash != null), isTrue);
  });

  test('PCM16 WAV streaming produces the same v1 fingerprint as full decode', () async {
    const sampleRate = 11025;
    const channels = 2;
    final interleaved = <double>[];
    for (var frame = 0; frame < sampleRate * 12; frame++) {
      final t = frame / sampleRate;
      final sample = 0.6 * math.sin(2 * math.pi * 330 * t) +
          0.2 * math.sin(2 * math.pi * 990 * t);
      interleaved..add(sample)..add(sample * 0.75);
    }
    final file = File('${directory.path}/stream-parity.wav');
    await file.writeAsBytes(_wavPcm16(
      sampleRate: sampleRate,
      channels: channels,
      samples: interleaved,
    ));
    const algorithm = SpectralLandmarkFingerprint(segmentDurationMs: 3000);
    final fullAudio = await const WavPcm16Decoder().decode(file.path);
    final chunkAudio = await const WavPcm16StreamDecoder(chunkFrames: 3072).open(file.path);
    final expected = await algorithm.generate(fullAudio);
    final actual = await algorithm.generateFromChunks(chunkAudio);
    expect(actual.bytes, expected.bytes);
    expect(actual.frameCount, expected.frameCount);
    expect(
      actual.segments.map((s) => [s.segmentIndex, s.startMs, s.endMs, s.dataOffsetBytes, s.dataLengthBytes, s.signatureHash]).toList(),
      expected.segments.map((s) => [s.segmentIndex, s.startMs, s.endMs, s.dataOffsetBytes, s.dataLengthBytes, s.signatureHash]).toList(),
    );
  });

  test('normalizes non-11025 WAVs to mono identically in full and streamed decode', () async {
    const sourceRate = 8000;
    const channels = 2;
    final interleaved = <double>[];
    for (var frame = 0; frame < sourceRate * 3; frame++) {
      final t = frame / sourceRate;
      final left = 0.65 * math.sin(2 * math.pi * 440 * t);
      final right = 0.45 * math.sin(2 * math.pi * 660 * t);
      interleaved..add(left)..add(right);
    }
    final file = File('${directory.path}/normalize-8k-stereo.wav');
    await file.writeAsBytes(_wavPcm16(
      sampleRate: sourceRate,
      channels: channels,
      samples: interleaved,
    ));
    final full = await const WavPcm16Decoder().decode(file.path);
    final stream = await const WavPcm16StreamDecoder(chunkFrames: 1024).open(file.path);
    final streamedSamples = <double>[];
    await for (final chunk in stream.chunks) {
      streamedSamples.addAll(chunk);
    }
    expect(full.sampleRate, 11025);
    expect(full.channels, 1);
    expect(stream.sampleRate, 11025);
    expect(stream.channels, 1);
    expect(full.frameCount, 33075);
    expect(stream.frameCount, full.frameCount);
    expect(streamedSamples, hasLength(full.samples.length));
    for (var i = 0; i < full.samples.length; i++) {
      expect(streamedSamples[i], closeTo(full.samples[i], 1e-6), reason: 'normalized sample $i');
    }
    const algorithm = SpectralLandmarkFingerprint(segmentDurationMs: 1000);
    final expected = await algorithm.generate(full);
    final fingerprintStream = await const WavPcm16StreamDecoder(chunkFrames: 1024).open(file.path);
    final actual = await algorithm.generateFromChunks(fingerprintStream);
    expect(actual.bytes, expected.bytes);
    expect(actual.frameCount, expected.frameCount);
    expect(
      actual.segments.map((s) => [s.segmentIndex, s.startMs, s.endMs, s.dataOffsetBytes, s.dataLengthBytes, s.signatureHash]).toList(),
      expected.segments.map((s) => [s.segmentIndex, s.startMs, s.endMs, s.dataOffsetBytes, s.dataLengthBytes, s.signatureHash]).toList(),
    );
  });

  test('different tones produce different fingerprint artifacts', () async {
    final algorithm = const SpectralLandmarkFingerprint();
    final a = DecodedAudio(
      samples: Float32List.fromList(_tone(11025, 440)),
      sampleRate: 11025,
      channels: 1,
    );
    final b = DecodedAudio(
      samples: Float32List.fromList(_tone(11025, 880)),
      sampleRate: 11025,
      channels: 1,
    );

    final first = await algorithm.generate(a);
    final second = await algorithm.generate(b);

    expect(first.bytes, isNot(orderedEquals(second.bytes)));
  });
}

List<double> _tone(int sampleCount, double frequency) {
  return List<double>.generate(
    sampleCount,
    (index) => 0.7 * math.sin(2 * math.pi * frequency * index / 11025),
  );
}

Uint8List _wavPcm16({
  required int sampleRate,
  required int channels,
  required List<double> samples,
}) {
  final dataLength = samples.length * 2;
  final bytes = Uint8List(44 + dataLength);
  final data = ByteData.sublistView(bytes);
  void putText(int offset, String value) {
    bytes.setRange(offset, offset + value.length, value.codeUnits);
  }

  putText(0, 'RIFF');
  data.setUint32(4, 36 + dataLength, Endian.little);
  putText(8, 'WAVE');
  putText(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, channels, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * channels * 2, Endian.little);
  data.setUint16(32, channels * 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  putText(36, 'data');
  data.setUint32(40, dataLength, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final value = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(44 + i * 2, value, Endian.little);
  }
  return bytes;
}
