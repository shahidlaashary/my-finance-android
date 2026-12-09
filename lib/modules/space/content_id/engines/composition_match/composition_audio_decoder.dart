import 'dart:io';
import 'dart:typed_data';
import 'package:audio_decode/audio_decode.dart' as audio;
import 'package:flutter/services.dart';
import '../audio_fingerprint/auto_audio_decoder.dart';
import '../audio_fingerprint/pcm_normalizer.dart';

/// Composition-specific decoder preserving the model's 22.05 kHz input profile.
class CompositionAudioDecoder {
  const CompositionAudioDecoder();
  static const int targetSampleRate = 22050;
  static const MethodChannel _nativeCodec = MethodChannel('my_finance/content_id_audio');
  static const Set<String> _nativeContainerExtensions = {
    'm4a', 'aac', 'flac', 'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv',
  };

  Future<Float32List> decode(String path) async {
    final file = File(path);
    if (!await file.exists()) throw FileSystemException('Composition source file is missing.', path);
    final extension = path.split('.').last.toLowerCase();
    if (!AutoAudioDecoder.supportedExtensions.contains(extension)) {
      throw FormatException('Unsupported composition audio format: .$extension');
    }
    final encodedLength = await file.length();
    if (encodedLength <= 0 || encodedLength > AutoAudioDecoder.maxEncodedFileBytes) {
      throw const FormatException('Composition audio must be non-empty and no larger than 200 MB.');
    }

    if (Platform.isAndroid && _nativeContainerExtensions.contains(extension)) {
      final decoded = await _nativeCodec.invokeMapMethod<String, Object?>('decodeAudioFile', {'path': path});
      if (decoded == null) throw const FormatException('Android audio decoder returned no PCM data.');
      final pcm = decoded['pcm16'];
      final sourceRate = decoded['sampleRate'];
      final channels = decoded['channels'];
      if (pcm is! Uint8List || sourceRate is! int || channels is! int ||
          sourceRate <= 0 || channels < 1 || channels > 8 ||
          pcm.isEmpty || pcm.lengthInBytes % (channels * 2) != 0) {
        throw const FormatException('Android audio decoder returned invalid PCM data.');
      }
      final data = ByteData.sublistView(pcm);
      final frames = pcm.lengthInBytes ~/ (channels * 2);
      final interleaved = Float32List(frames * channels);
      for (var i = 0; i < interleaved.length; i++) {
        interleaved[i] = data.getInt16(i * 2, Endian.little) / 32768.0;
      }
      return const PcmNormalizer(targetSampleRate: targetSampleRate).normalizeInterleaved(
        interleaved, sourceSampleRate: sourceRate, channels: channels,
      );
    }

    if (!Platform.isAndroid && const {'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv'}.contains(extension)) {
      throw FormatException('Audio tracks inside video containers are currently supported only on Android.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw const FormatException('Composition source is empty.');
    final decoded = audio.decodeAudio(bytes);
    if (decoded.frameCount <= 0 || decoded.sampleRate <= 0) {
      throw const FormatException('Composition source contains no decodable samples.');
    }
    final mono = decoded.toMono();
    return const PcmNormalizer(targetSampleRate: targetSampleRate).normalizeInterleaved(
      mono.toFloat32(), sourceSampleRate: mono.sampleRate, channels: 1,
    );
  }
}
