import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:audio_decode/audio_decode.dart' as audio;
import 'audio_fingerprint_contracts.dart';
import 'pcm_normalizer.dart';
import 'wav_pcm16_stream_decoder.dart';
import '../../application/services/processing_cancelled_exception.dart';

/// Decodes supported audio containers and normalizes fingerprint input to
/// mono 11,025 Hz PCM. Production decoding runs in a worker isolate from the
/// fingerprint engine so large imports do not block Flutter's UI isolate.
class AutoAudioDecoder implements AudioDecoder {
  const AutoAudioDecoder();

  static const int fingerprintSampleRate = 11025;

  // audio_decode currently decodes a complete input buffer. Keep the
  // temporary 200 MB ceiling until bounded-memory streaming is implemented.
  static const int maxEncodedFileBytes = 200 * 1024 * 1024;
  static const Set<String> supportedExtensions = {'mp3', 'ogg', 'wav', 'm4a', 'aac', 'flac', 'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv'};
  static const Set<String> _nativeContainerExtensions = {'m4a', 'aac', 'flac', 'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv'};
  static const MethodChannel _nativeCodec = MethodChannel('my_finance/studio_audio');

  @override
  Future<DecodedAudio> decode(String managedMediaPath) async {
    final file = File(managedMediaPath);
    if (!await file.exists()) {
      throw FileSystemException('Audio source does not exist.', managedMediaPath);
    }
    final extension = managedMediaPath.split('.').last.toLowerCase();
    if (!supportedExtensions.contains(extension)) {
      throw FormatException(
        'Unsupported media format: .$extension. Audio Match supports audio files and video containers with an audio track.',
      );
    }
    final length = await file.length();
    if (length == 0) throw const FormatException('Audio source is empty.');
    if (length > maxEncodedFileBytes) {
      throw const FormatException(
        'Audio file exceeds the current 200 MB decoding limit. Import a smaller or segmented copy.',
      );
    }

    if (_nativeContainerExtensions.contains(extension) && Platform.isAndroid) {
      return _decodeWithAndroidCodec(managedMediaPath);
    }
    if (!Platform.isAndroid && const {'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv'}.contains(extension)) {
      throw FormatException('Audio tracks inside video containers are currently supported only on Android.');
    }

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw const FormatException('Audio source is empty.');
    _validateContainerHeader(bytes, extension);

    final decoded = audio.decodeAudio(bytes);
    if (decoded.frameCount <= 0 || decoded.sampleRate <= 0) {
      throw const FormatException('Audio source contains no decodable samples.');
    }

    // Mix stereo/multichannel sources consistently before resampling so
    // fingerprint frame indices and offsets use one canonical audio profile.
    final mono = decoded.toMono();
    final samples = const PcmNormalizer().normalizeInterleaved(
      mono.toFloat32(),
      sourceSampleRate: mono.sampleRate,
      channels: 1,
    );
    if (samples.isEmpty) {
      throw const FormatException('Audio decoding produced no PCM samples.');
    }

    return DecodedAudio(
      samples: samples,
      sampleRate: fingerprintSampleRate,
      channels: 1,
    );
  }

  /// Android native decoding streams PCM into a private temporary file and
  /// returns a bounded Dart stream, avoiding a full decoded PCM byte array.
  Future<DecodedAudioChunks> decodeNativeAudioChunks(
    String path, {
    Future<bool> Function()? shouldCancel,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Native PCM streaming is only available on Android.');
    }
    final token = DateTime.now().microsecondsSinceEpoch.toString();
    Timer? cancellationTimer;
    var cancellationSent = false;
    if (shouldCancel != null) {
      cancellationTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
        if (cancellationSent || !await shouldCancel()) return;
        cancellationSent = true;
        try {
          await _nativeCodec.invokeMethod<bool>('cancelDecode', {'token': token});
        } catch (_) {
          // The decode may finish or fail before the cancellation message arrives.
        }
      });
    }
    String? temporaryPcmPath;
    try {
      final decoded = await _nativeCodec.invokeMapMethod<String, Object?>(
        'decodeAudioFileToPcmFile',
        {'path': path, 'token': token},
      );
      if (decoded == null) throw const FormatException('Android native streaming decoder returned no metadata.');
      final pcmPath = decoded['path'];
      if (pcmPath is String) temporaryPcmPath = pcmPath;
      final sampleRate = decoded['sampleRate'];
      final channels = decoded['channels'];
      final frameCount = decoded['frameCount'];
      if (pcmPath is! String || pcmPath.isEmpty || sampleRate is! int ||
          channels is! int || frameCount is! int || sampleRate <= 0 ||
          channels < 1 || channels > 8 || frameCount <= 0) {
        throw const FormatException('Android native streaming decoder returned invalid PCM metadata.');
      }
      if (shouldCancel != null && await shouldCancel()) {
        await _nativeCodec.invokeMethod<bool>('releasePcmFile', {'path': pcmPath});
        final pcmFile = File(pcmPath);
        if (await pcmFile.exists()) await pcmFile.delete();
        throw const ProcessingCancelledException();
      }
      return await const WavPcm16StreamDecoder().openRawPcmFile(
        pcmPath,
        sampleRate: sampleRate,
        channels: channels,
        sourceFrameCount: frameCount,
        onDispose: () async {
          await _nativeCodec.invokeMethod<bool>('releasePcmFile', {'path': pcmPath});
        },
      );
    } catch (error) {
      if (temporaryPcmPath != null) {
        try {
          await _nativeCodec.invokeMethod<bool>('releasePcmFile', {'path': temporaryPcmPath});
        } catch (_) {}
        final tempFile = File(temporaryPcmPath!);
        if (await tempFile.exists()) await tempFile.delete();
      }
      if (shouldCancel != null && await shouldCancel()) {
        throw const ProcessingCancelledException();
      }
      rethrow;
    } finally {
      cancellationTimer?.cancel();
    }
  }

  Future<DecodedAudio> _decodeWithAndroidCodec(String path) async {
    final decoded = await _nativeCodec.invokeMapMethod<String, Object?>(
      'decodeAudioFile',
      {'path': path},
    );
    if (decoded == null) {
      throw const FormatException('Android audio decoder returned no data.');
    }
    final pcm = decoded['pcm16'];
    final sourceRate = decoded['sampleRate'];
    final channels = decoded['channels'];
    if (pcm is! Uint8List || sourceRate is! int || channels is! int ||
        sourceRate <= 0 || (channels != 1 && channels != 2) ||
        pcm.isEmpty || pcm.lengthInBytes % (channels * 2) != 0) {
      throw const FormatException('Android audio decoder returned invalid PCM data.');
    }

    final bytes = ByteData.sublistView(pcm);
    final sourceFrames = pcm.lengthInBytes ~/ (channels * 2);
    final mono = Float32List(sourceFrames);
    for (var frame = 0; frame < sourceFrames; frame++) {
      var sum = 0.0;
      for (var channel = 0; channel < channels; channel++) {
        sum += bytes.getInt16((frame * channels + channel) * 2, Endian.little) / 32768.0;
      }
      mono[frame] = sum / channels;
    }

    final targetFrames = (sourceFrames * fingerprintSampleRate / sourceRate).round();
    if (targetFrames <= 0) {
      throw const FormatException('Audio decoding produced no PCM samples.');
    }
    final normalized = Float32List(targetFrames);
    for (var frame = 0; frame < targetFrames; frame++) {
      final position = frame * sourceRate / fingerprintSampleRate;
      final left = position.floor().clamp(0, sourceFrames - 1);
      final right = (left + 1).clamp(0, sourceFrames - 1);
      final fraction = position - left;
      normalized[frame] = mono[left] * (1 - fraction) + mono[right] * fraction;
    }
    return DecodedAudio(
      samples: normalized,
      sampleRate: fingerprintSampleRate,
      channels: 1,
    );
  }

  void _validateContainerHeader(List<int> bytes, String extension) {
    if (extension == 'wav') {
      if (bytes.length < 12 ||
          String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
          String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
        throw const FormatException('Invalid WAV file header.');
      }
    } else if (extension == 'ogg') {
      if (bytes.length < 4 ||
          String.fromCharCodes(bytes.sublist(0, 4)) != 'OggS') {
        throw const FormatException('Invalid OGG file header.');
      }
    } else if (extension == 'flac') {
      if (bytes.length < 4 || String.fromCharCodes(bytes.sublist(0, 4)) != 'fLaC') {
        throw const FormatException('Invalid FLAC file header.');
      }
    } else if (extension == 'aac') {
      final adts = bytes.length >= 2 && bytes[0] == 0xff && (bytes[1] & 0xf6) == 0xf0;
      if (!adts) throw const FormatException('Invalid AAC ADTS file header.');
    } else if (const {'m4a', 'mp4', 'm4v', 'mov', '3gp'}.contains(extension)) {
      if (bytes.length < 12 || String.fromCharCodes(bytes.sublist(4, 8)) != 'ftyp') {
        throw FormatException('Invalid $extension container header.');
      }
    } else if (const {'webm', 'mkv'}.contains(extension)) {
      if (bytes.length < 4 || bytes[0] != 0x1a || bytes[1] != 0x45 || bytes[2] != 0xdf || bytes[3] != 0xa3) {
        throw FormatException('Invalid $extension container header.');
      }
    } else {
      final hasId3 =
          bytes.length >= 3 && String.fromCharCodes(bytes.sublist(0, 3)) == 'ID3';
      final hasMpegSync =
          bytes.length >= 2 && bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0;
      if (!hasId3 && !hasMpegSync) {
        throw const FormatException('Invalid MP3 file header.');
      }
    }
  }
}
