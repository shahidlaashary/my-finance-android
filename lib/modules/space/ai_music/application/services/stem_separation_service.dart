import 'dart:async';

import 'package:flutter/services.dart';

/// Android on-device Demucs v4.1 source separation and model management.
class StemSeparationService {
  static const MethodChannel _methods = MethodChannel('my_finance/ai_music');
  static const EventChannel _events = EventChannel('my_finance/stem_events');

  Stream<Map<String, dynamic>> get progress => _events
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map));

  Future<Map<String, dynamic>> modelStatus() async {
    final result = await _methods.invokeMapMethod<String, dynamic>('stemModelStatus');
    return result ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> downloadModel() async {
    final result = await _methods.invokeMapMethod<String, dynamic>('downloadStemModel');
    return result ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> separate({
    required String inputPath,
    required String outputDirectory,
    required int sampleRate,
    required int channels,
    required List<String> selectedSources,
  }) async {
    final result = await _methods.invokeMapMethod<String, dynamic>('separateStems', {
      'inputPath': inputPath,
      'outputDir': outputDirectory,
      'sampleRate': sampleRate,
      'channels': channels,
      'selectedSources': selectedSources,
    });
    return result ?? <String, dynamic>{};
  }

  Future<void> cancel() => _methods.invokeMethod<void>('cancelStemSeparation');
}
