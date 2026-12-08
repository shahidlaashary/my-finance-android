import 'dart:typed_data';

/// Canonical fingerprint PCM profile: mono float samples at 11,025 Hz.
/// Uses linear interpolation for full-buffer and streaming decode paths.
class PcmNormalizer {
  const PcmNormalizer({this.targetSampleRate = 11025});

  final int targetSampleRate;

  Float32List normalizeInterleaved(
    Float32List samples, {
    required int sourceSampleRate,
    required int channels,
  }) {
    if (sourceSampleRate <= 0 || channels <= 0 || samples.length % channels != 0) {
      throw ArgumentError('Invalid PCM rate, channel count, or frame alignment.');
    }
    final sourceFrames = samples.length ~/ channels;
    if (sourceFrames == 0) return Float32List(0);
    final mono = Float32List(sourceFrames);
    for (var frame = 0; frame < sourceFrames; frame++) {
      var sum = 0.0;
      for (var channel = 0; channel < channels; channel++) {
        sum += samples[frame * channels + channel];
      }
      mono[frame] = sum / channels;
    }
    if (sourceSampleRate == targetSampleRate) return mono;
    final targetFrames = normalizedFrameCount(sourceFrames, sourceSampleRate);
    if (targetFrames <= 0) return Float32List(0);
    final normalized = Float32List(targetFrames);
    for (var frame = 0; frame < targetFrames; frame++) {
      final position = frame * sourceSampleRate / targetSampleRate;
      final left = position.floor().clamp(0, sourceFrames - 1);
      final right = (left + 1).clamp(0, sourceFrames - 1);
      final fraction = position - left;
      normalized[frame] = mono[left] * (1 - fraction) + mono[right] * fraction;
    }
    return normalized;
  }

  int normalizedFrameCount(int sourceFrames, int sourceSampleRate) {
    if (sourceFrames < 0 || sourceSampleRate <= 0) {
      throw ArgumentError('Invalid source frame count or sample rate.');
    }
    return (sourceFrames * targetSampleRate / sourceSampleRate).round();
  }
}
