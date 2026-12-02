import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'audio_fingerprint_contracts.dart';
import 'wav_pcm16_stream_decoder.dart';
import '../../application/services/processing_cancelled_exception.dart';
import '../../domain/entities/audio_fingerprint_identity.dart';

/// Deterministic spectral-peak fingerprint generator.
///
/// It stores compact time/frequency landmarks rather than audio samples.
/// Algorithm changes must use a new algorithmVersion.
class SpectralLandmarkFingerprint
    implements AudioFingerprintAlgorithm {
  const SpectralLandmarkFingerprint({
    this.fftSize = 2048,
    this.hopSize = 1024,
    this.peaksPerFrame = 5,
    this.segmentDurationMs = 10000,
  })  : assert(fftSize >= 256),
        assert((fftSize & (fftSize - 1)) == 0),
        assert(hopSize > 0),
        assert(peaksPerFrame > 0),
        assert(segmentDurationMs > 0);

  final int fftSize;
  final int hopSize;
  final int peaksPerFrame;
  final int segmentDurationMs;

  @override
  String get algorithmKey => AudioFingerprintIdentity.algorithmKey;

  @override
  String get algorithmVersion => AudioFingerprintIdentity.algorithmVersion;

  @override
  String get fingerprintFormat => AudioFingerprintIdentity.formatV1;

  @override
  Future<AudioFingerprintOutput> generate(
    DecodedAudio audio,
  ) => generateCancellable(audio);

  /// Preserves the v1 output while checking cancellation between FFT frames.
  Future<AudioFingerprintOutput> generateCancellable(
    DecodedAudio audio, {
    Future<bool> Function()? shouldCancel,
  }) async {
    // Read interleaved PCM directly into the FFT window. Avoid allocating a
    // second full-length mono buffer for stereo/multichannel recordings.
    if (audio.frameCount < fftSize) {
      throw ArgumentError('Audio is shorter than one fingerprint analysis frame.');
    }

    final outputBytes = BytesBuilder(copy: false);
    final segments = <AudioFingerprintSegmentData>[];
    final currentSegmentBytes = <int>[];
    final real = List<double>.filled(fftSize, 0);
    final imaginary = List<double>.filled(fftSize, 0);
    final magnitudes = List<double>.filled(fftSize ~/ 2, 0);
    final candidates = <int>[];
    final window = List<double>.generate(
      fftSize,
      (i) => 0.5 - 0.5 * math.cos(2 * math.pi * i / (fftSize - 1)),
      growable: false,
    );

    var frameIndex = 0;
    var activeSegmentKey = -1;
    var activeSegmentOffset = 0;
    var activeSegmentLength = 0;
    void finishSegment() {
      if (activeSegmentLength == 0) return;
      final segmentStartMs = activeSegmentKey * segmentDurationMs;
      segments.add(
        AudioFingerprintSegmentData(
          segmentIndex: segments.length,
          startMs: segmentStartMs,
          endMs: math.min(
            audio.durationMs,
            segmentStartMs + segmentDurationMs,
          ).toInt(),
          dataOffsetBytes: activeSegmentOffset,
          dataLengthBytes: activeSegmentLength,
          signatureHash: sha256.convert(currentSegmentBytes).toString(),
        ),
      );
      currentSegmentBytes.clear();
      activeSegmentLength = 0;
    }

    for (var start = 0; start + fftSize <= audio.frameCount; start += hopSize) {
      if (frameIndex % 32 == 0) {
        if (shouldCancel != null) {
          if (await shouldCancel()) {
            throw const ProcessingCancelledException();
          }
        } else {
          // Yield between bounded FFT batches so callers without an explicit
          // cancellation callback do not monopolize the UI isolate.
          await Future<void>.delayed(Duration.zero);
        }
      }
      for (var i = 0; i < fftSize; i++) {
        final frameOffset = (start + i) * audio.channels;
        var sample = audio.samples[frameOffset];
        if (audio.channels > 1) {
          var sum = 0.0;
          for (var channel = 0; channel < audio.channels; channel++) {
            sum += audio.samples[frameOffset + channel];
          }
          sample = sum / audio.channels;
        }
        real[i] = sample * window[i];
        imaginary[i] = 0;
      }
      _fft(real, imaginary);

      for (var bin = 0; bin < magnitudes.length; bin++) {
        magnitudes[bin] = 0;
      }
      for (var bin = 1; bin < magnitudes.length; bin++) {
        magnitudes[bin] = math.sqrt(
          real[bin] * real[bin] + imaginary[bin] * imaginary[bin],
        );
      }

      candidates.clear();
      for (var bin = 4; bin < magnitudes.length - 1; bin++) {
        if (magnitudes[bin] > magnitudes[bin - 1] &&
            magnitudes[bin] >= magnitudes[bin + 1]) {
          candidates.add(bin);
        }
      }
      candidates.sort((a, b) => magnitudes[b].compareTo(magnitudes[a]));
      final selected = candidates.take(peaksPerFrame);
      final timeMs = ((start + fftSize ~/ 2) * 1000 / audio.sampleRate).round();
      final segmentKey = timeMs ~/ segmentDurationMs;
      if (selected.isNotEmpty) {
        if (activeSegmentKey != segmentKey) {
          finishSegment();
          activeSegmentKey = segmentKey;
          activeSegmentOffset = outputBytes.length;
        }
        for (final bin in selected) {
          // Eight-byte record: frame index, FFT bin, and normalized peak strength.
          final strength = (math.log(1 + magnitudes[bin]) * 4096)
              .round()
              .clamp(0, 65535)
              .toInt();
          final record = Uint8List(8);
          final view = ByteData.sublistView(record);
          view.setUint32(0, frameIndex, Endian.little);
          view.setUint16(4, bin, Endian.little);
          view.setUint16(6, strength, Endian.little);
          outputBytes.add(record);
          currentSegmentBytes.addAll(record);
          activeSegmentLength += record.length;
        }
      }
      frameIndex++;
    }
    finishSegment();

    return AudioFingerprintOutput(
      bytes: outputBytes.takeBytes(),
      frameCount: frameIndex,
      segments: segments,
    );
  }

  /// Fingerprints a decoded PCM stream with a bounded rolling sample window.
  /// The emitted v1 records are identical to [generateCancellable].
  Future<AudioFingerprintOutput> generateFromChunks(
    DecodedAudioChunks audio, {
    Future<bool> Function()? shouldCancel,
  }) async {
    if (audio.frameCount < fftSize) {
      throw ArgumentError('Audio is shorter than one fingerprint analysis frame.');
    }
    final outputBytes = BytesBuilder(copy: false);
    final segments = <AudioFingerprintSegmentData>[];
    final currentSegmentBytes = <int>[];
    final real = List<double>.filled(fftSize, 0);
    final imaginary = List<double>.filled(fftSize, 0);
    final magnitudes = List<double>.filled(fftSize ~/ 2, 0);
    final candidates = <int>[];
    final window = List<double>.generate(
      fftSize,
      (i) => 0.5 - 0.5 * math.cos(2 * math.pi * i / (fftSize - 1)),
      growable: false,
    );
    var pending = Float32List(0);
    var pendingFrames = 0;
    var nextStart = 0;
    var frameIndex = 0;
    var activeSegmentKey = -1;
    var activeSegmentOffset = 0;
    var activeSegmentLength = 0;

    void finishSegment() {
      if (activeSegmentLength == 0) return;
      final segmentStartMs = activeSegmentKey * segmentDurationMs;
      segments.add(AudioFingerprintSegmentData(
        segmentIndex: segments.length,
        startMs: segmentStartMs,
        endMs: math.min(audio.durationMs, segmentStartMs + segmentDurationMs).toInt(),
        dataOffsetBytes: activeSegmentOffset,
        dataLengthBytes: activeSegmentLength,
        signatureHash: sha256.convert(currentSegmentBytes).toString(),
      ));
      currentSegmentBytes.clear();
      activeSegmentLength = 0;
    }

    void processFrame(int start) {
      for (var i = 0; i < fftSize; i++) {
        final offset = (start + i) * audio.channels;
        var sample = pending[offset];
        if (audio.channels > 1) {
          var sum = 0.0;
          for (var channel = 0; channel < audio.channels; channel++) {
            sum += pending[offset + channel];
          }
          sample = sum / audio.channels;
        }
        real[i] = sample * window[i];
        imaginary[i] = 0;
      }
      _fft(real, imaginary);
      for (var bin = 0; bin < magnitudes.length; bin++) {
        magnitudes[bin] = 0;
      }
      for (var bin = 1; bin < magnitudes.length; bin++) {
        magnitudes[bin] = math.sqrt(real[bin] * real[bin] + imaginary[bin] * imaginary[bin]);
      }
      candidates.clear();
      for (var bin = 4; bin < magnitudes.length - 1; bin++) {
        if (magnitudes[bin] > magnitudes[bin - 1] &&
            magnitudes[bin] >= magnitudes[bin + 1]) {
          candidates.add(bin);
        }
      }
      candidates.sort((a, b) => magnitudes[b].compareTo(magnitudes[a]));
      final selected = candidates.take(peaksPerFrame);
      final timeMs = ((frameIndex * hopSize + fftSize ~/ 2) * 1000 /
              audio.sampleRate).round();
      final segmentKey = timeMs ~/ segmentDurationMs;
      if (selected.isNotEmpty) {
        if (activeSegmentKey != segmentKey) {
          finishSegment();
          activeSegmentKey = segmentKey;
          activeSegmentOffset = outputBytes.length;
        }
        for (final bin in selected) {
          final strength = (math.log(1 + magnitudes[bin]) * 4096)
              .round().clamp(0, 65535).toInt();
          final record = Uint8List(8);
          final view = ByteData.sublistView(record);
          view.setUint32(0, frameIndex, Endian.little);
          view.setUint16(4, bin, Endian.little);
          view.setUint16(6, strength, Endian.little);
          outputBytes.add(record);
          currentSegmentBytes.addAll(record);
          activeSegmentLength += record.length;
        }
      }
      frameIndex++;
    }

    await for (final chunk in audio.chunks) {
      if (shouldCancel != null && await shouldCancel()) {
        throw const ProcessingCancelledException();
      }
      if (chunk.length % audio.channels != 0) {
        throw const FormatException('PCM chunk ends inside a sample frame.');
      }
      final joined = Float32List(pending.length + chunk.length)
        ..setRange(0, pending.length, pending)
        ..setRange(pending.length, pending.length + chunk.length, chunk);
      pending = joined;
      pendingFrames = pending.length ~/ audio.channels;
      while (nextStart + fftSize <= pendingFrames) {
        if (frameIndex % 32 == 0) {
          if (shouldCancel != null) {
            if (await shouldCancel()) {
              throw const ProcessingCancelledException();
            }
          } else {
            await Future<void>.delayed(Duration.zero);
          }
        }
        processFrame(nextStart);
        nextStart += hopSize;
      }
      if (nextStart > 0) {
        final dropFrames = math.min(nextStart, pendingFrames).toInt();
        final dropSamples = dropFrames * audio.channels;
        pending = Float32List.fromList(pending.sublist(dropSamples));
        pendingFrames -= dropFrames;
        nextStart -= dropFrames;
      }
    }
    if (frameIndex != 1 + (audio.frameCount - fftSize) ~/ hopSize) {
      throw const FormatException('PCM stream ended before the declared frame count.');
    }
    finishSegment();
    return AudioFingerprintOutput(
      bytes: outputBytes.takeBytes(),
      frameCount: frameIndex,
      segments: segments,
    );
  }

  void _fft(List<double> real, List<double> imaginary) {
    final n = real.length;
    var j = 0;
    for (var i = 1; i < n; i++) {
      var bit = n >> 1;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final realValue = real[i];
        real[i] = real[j];
        real[j] = realValue;
        final imaginaryValue = imaginary[i];
        imaginary[i] = imaginary[j];
        imaginary[j] = imaginaryValue;
      }
    }

    for (var length = 2; length <= n; length <<= 1) {
      final angle = -2 * math.pi / length;
      final wLengthReal = math.cos(angle);
      final wLengthImaginary = math.sin(angle);
      for (var start = 0; start < n; start += length) {
        var wReal = 1.0;
        var wImaginary = 0.0;
        for (var k = 0; k < length ~/ 2; k++) {
          final even = start + k;
          final odd = even + length ~/ 2;
          final oddReal =
              real[odd] * wReal - imaginary[odd] * wImaginary;
          final oddImaginary =
              real[odd] * wImaginary + imaginary[odd] * wReal;
          real[odd] = real[even] - oddReal;
          imaginary[odd] = imaginary[even] - oddImaginary;
          real[even] += oddReal;
          imaginary[even] += oddImaginary;

          final nextWReal = wReal * wLengthReal -
              wImaginary * wLengthImaginary;
          wImaginary = wReal * wLengthImaginary +
              wImaginary * wLengthReal;
          wReal = nextWReal;
        }
      }
    }
  }
}
