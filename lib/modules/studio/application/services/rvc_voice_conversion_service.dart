import 'dart:async';

import 'package:flutter/services.dart';

/// Offline RVC ONNX model loading and chunked voice conversion.
class RvcVoiceConversionService {
  static const MethodChannel _methods = MethodChannel('my_finance/ai_music');
  static const EventChannel _events = EventChannel('my_finance/rvc_events');

  Stream<Map<String, dynamic>> get progress => _events
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map));

  Future<Map<String, dynamic>> loadModels({
    required String synthesizerPath,
    required String hubertPath,
    required String rmvpePath,
  }) async {
    final result = await _methods.invokeMapMethod<String, dynamic>('loadRvcModels', {
      'synthPath': synthesizerPath,
      'hubertPath': hubertPath,
      'rmvpePath': rmvpePath,
    });
    return result ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> convert({
    required String inputPath,
    required String outputPath,
    int pitchShift = 0,
    int speakerId = 0,
  }) async {
    final result = await _methods.invokeMapMethod<String, dynamic>('convertRvcVoice', {
      'inputPath': inputPath,
      'outputPath': outputPath,
      'pitchShift': pitchShift,
      'speakerId': speakerId,
    });
    return result ?? <String, dynamic>{};
  }

  Future<void> cancel() => _methods.invokeMethod<void>('cancelRvcConversion');
}
