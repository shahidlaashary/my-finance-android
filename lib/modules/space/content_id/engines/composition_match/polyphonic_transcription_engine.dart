import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../../application/services/processing_cancelled_exception.dart';
import 'composition_audio_decoder.dart';
import 'polyphonic_model_manager.dart';

/// Note events and duration produced by the polyphonic audio transcription model.
class PolyphonicTranscription {
  const PolyphonicTranscription({required this.events, required this.durationMs});
  final List<Map<String, Object?>> events;
  final int durationMs;
}

/// Android ONNX Runtime bridge for full multi-note transcription.
class PolyphonicTranscriptionEngine {
  PolyphonicTranscriptionEngine({
    CompositionAudioDecoder? decoder,
    PolyphonicModelManager? modelManager,
  })  : decoder = decoder ?? const CompositionAudioDecoder(),
        modelManager = modelManager ?? PolyphonicModelManager();

  static const MethodChannel _channel = MethodChannel('my_finance/content_id_polyphonic');
  final CompositionAudioDecoder decoder;
  final PolyphonicModelManager modelManager;

  Future<PolyphonicTranscription> transcribe(
    String audioPath, {
    Future<bool> Function()? shouldCancel,
    void Function(int receivedBytes, int totalBytes)? onModelProgress,
  }) async {
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    final modelPath = await modelManager.ensureModel(onProgress: onModelProgress);
    if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
    final samples = await decoder.decode(audioPath);
    if (samples.isEmpty) throw const FormatException('Composition audio decoding produced no samples.');
    if (samples.length > 50 * 1024 * 1024) {
      throw const FormatException('Decoded composition audio exceeds the 200 MB PCM limit.');
    }

    final tempDirectory = await modelManager.temporaryDirectory;
    final tempFile = File(p.join(tempDirectory.path, 'composition_' +
        DateTime.now().microsecondsSinceEpoch.toString() + '.f32'));
    await tempFile.writeAsBytes(
      samples.buffer.asUint8List(samples.offsetInBytes, samples.lengthInBytes),
      flush: true,
    );

    Timer? cancellationTimer;
    var cancellationSent = false;
    if (shouldCancel != null) {
      cancellationTimer = Timer.periodic(const Duration(milliseconds: 180), (_) async {
        if (cancellationSent || !await shouldCancel()) return;
        cancellationSent = true;
        try {
          await _channel.invokeMethod<bool>('cancel');
        } catch (_) {
          // Inference may finish before the cancellation call arrives.
        }
      });
    }

    try {
      final raw = await _channel.invokeListMethod<dynamic>(
        'transcribe',
        {'pcmPath': tempFile.path, 'modelPath': modelPath},
      );
      final events = (raw ?? const <dynamic>[])
          .whereType<Map>()
          .map((event) => Map<String, Object?>.from(event))
          .toList(growable: false);
      if (shouldCancel != null && await shouldCancel()) throw const ProcessingCancelledException();
      return PolyphonicTranscription(
        events: events,
        durationMs: (samples.length * 1000 / CompositionAudioDecoder.targetSampleRate).round(),
      );
    } on PlatformException catch (error) {
      if (error.code == 'CANCELLED' || (shouldCancel != null && await shouldCancel())) {
        throw const ProcessingCancelledException();
      }
      rethrow;
    } finally {
      cancellationTimer?.cancel();
      if (await tempFile.exists()) await tempFile.delete();
    }
  }
}
