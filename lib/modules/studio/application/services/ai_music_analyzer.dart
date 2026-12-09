import 'dart:math' as math;

import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/audio_fingerprint_contracts.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/auto_audio_decoder.dart';

/// Lightweight offline audio analysis used by Studio AI Music. This is a heuristic fingerprint, not legal proof of
/// originality and not a substitute for source-separated stem analysis.
class AiMusicAnalyzer {
  const AiMusicAnalyzer();

  Future<Map<String, Object?>> analyze(String audioPath) async {
    final audio = await const AutoAudioDecoder().decode(audioPath);
    const frameSize = 4096;
    const hopSize = 2048;
    if (audio.frameCount < frameSize) {
      throw ArgumentError('Audio is too short for audio analysis.');
    }
    final energy = <double>[];
    final crossings = <double>[];
    final pitch = <double>[];
    final centroid = <double>[];
    for (var start = 0; start + frameSize <= audio.frameCount; start += hopSize) {
      var sum = 0.0;
      var crossingCount = 0;
      var weighted = 0.0;
      var total = 0.0;
      var previous = _mono(audio, start);
      for (var i = 0; i < frameSize; i += 4) {
        final sample = _mono(audio, start + i);
        sum += sample * sample;
        if ((sample >= 0) != (previous >= 0)) crossingCount++;
        previous = sample;
        final weight = sample.abs();
        weighted += i * weight;
        total += weight;
      }
      energy.add(math.sqrt(sum / (frameSize / 4)));
      crossings.add(crossingCount / (frameSize / 4));
      centroid.add(total == 0 ? 0 : weighted / total);
      if (pitch.length < 256) {
        pitch.add(_estimatePitch(audio, start, frameSize));
      }
    }
    final onsets = <double>[];
    for (var i = 1; i < energy.length; i++) {
      onsets.add(math.max(0, energy[i] - energy[i - 1]).toDouble());
    }
    final tempo = _estimateTempo(onsets, audio.sampleRate, hopSize);
    final pitchClasses = pitch
        .where((v) => v > 0)
        .map((hz) => ((69 + 12 * (math.log(hz / 440) / math.ln2)).round() % 12))
        .toList();
    final pitchIntervals = <int>[];
    for (var i = 1; i < pitchClasses.length; i++) {
      var delta = pitchClasses[i] - pitchClasses[i - 1];
      if (delta > 6) delta -= 12;
      if (delta < -6) delta += 12;
      pitchIntervals.add(delta);
    }
    return {
      'analysisVersion': 1,
      'durationMs': audio.durationMs,
      'estimatedTempoBpm': tempo,
      'rhythmEnvelope': _normalize(onsets, 96),
      'pitchIntervalContour': pitchIntervals.take(96).toList(),
      'pitchClassHistogram': List<int>.generate(12, (i) => pitchClasses.where((v) => v == i).length),
      'energyEnvelope': _normalize(energy, 96),
      'zeroCrossingProfile': _normalize(crossings, 48),
      'waveformShapeProxy': _normalize(centroid, 48),
      'limitations': 'Monophonic pitch estimate and frame-energy rhythm proxies. Full polyphonic melody transcription, stem-wise arrangement comparison and legal originality determination are not provided.',
    };
  }

  Map<String, double> compare(Map<String, Object?> a, Map<String, Object?> b) {
    double cosine(Object? left, Object? right) {
      if (left is! List || right is! List || left.isEmpty || right.isEmpty) return 0;
      final count = math.min(left.length, right.length);
      var dot = 0.0, aa = 0.0, bb = 0.0;
      for (var i = 0; i < count; i++) {
        final x = (left[i] as num).toDouble();
        final y = (right[i] as num).toDouble();
        dot += x * y;
        aa += x * x;
        bb += y * y;
      }
      if (aa == 0 || bb == 0) return 0;
      return (dot / math.sqrt(aa * bb)).clamp(0, 1).toDouble();
    }

    final rhythm = cosine(a['rhythmEnvelope'], b['rhythmEnvelope']);
    final energy = cosine(a['energyEnvelope'], b['energyEnvelope']);
    final pitch = cosine(a['pitchClassHistogram'], b['pitchClassHistogram']);
    final texture = cosine(a['zeroCrossingProfile'], b['zeroCrossingProfile']);
    final contour = _contourSimilarity(a['pitchIntervalContour'], b['pitchIntervalContour']);
    final leftTempo = a['estimatedTempoBpm'] as num?;
    final rightTempo = b['estimatedTempoBpm'] as num?;
    final tempo = leftTempo == null || rightTempo == null
        ? 0.0
        : (1 - ((leftTempo - rightTempo).abs() / math.max(leftTempo, rightTempo))).clamp(0, 1).toDouble();
    return {
      'rhythmSimilarity': rhythm,
      'energyShapeSimilarity': energy,
      'pitchClassSimilarity': pitch,
      'zeroCrossingTextureSimilarity': texture,
      'dominantPitchContourSimilarity': contour,
      'tempoSimilarity': tempo,
      'combinedHeuristicSimilarity': (rhythm * 0.25 + energy * 0.10 + pitch * 0.20 + texture * 0.10 + contour * 0.25 + tempo * 0.10).clamp(0, 1).toDouble(),
    };
  }

  double _contourSimilarity(Object? left, Object? right) {
    if (left is! List || right is! List || left.isEmpty || right.isEmpty) return 0;
    const samples = 96;
    var score = 0.0;
    for (var i = 0; i < samples; i++) {
      final aIndex = ((i * left.length) / samples).floor().clamp(0, left.length - 1).toInt();
      final bIndex = ((i * right.length) / samples).floor().clamp(0, right.length - 1).toInt();
      final a = (left[aIndex] as num).toInt();
      final b = (right[bIndex] as num).toInt();
      final difference = (a - b).abs();
      score += difference == 0 ? 1.0 : difference == 1 ? 0.65 : difference == 2 ? 0.3 : 0.0;
    }
    return score / samples;
  }

  double _mono(DecodedAudio audio, int frame) {
    var sum = 0.0;
    for (var c = 0; c < audio.channels; c++) {
      sum += audio.samples[frame * audio.channels + c];
    }
    return sum / audio.channels;
  }

  double _estimatePitch(DecodedAudio audio, int start, int frameSize) {
    final minLag = math.max(2, audio.sampleRate ~/ 1000).toInt();
    final maxLag = math.min(frameSize ~/ 2, audio.sampleRate ~/ 55).toInt();
    var bestLag = 0;
    var best = 0.0;
    for (var lag = minLag; lag <= maxLag; lag += 2) {
      var correlation = 0.0;
      var normA = 0.0;
      var normB = 0.0;
      for (var i = 0; i < frameSize - lag; i += 4) {
        final a = _mono(audio, start + i);
        final b = _mono(audio, start + i + lag);
        correlation += a * b;
        normA += a * a;
        normB += b * b;
      }
      final score = correlation / math.sqrt(normA * normB + 1e-12);
      if (score > best) {
        best = score;
        bestLag = lag;
      }
    }
    if (best < 0.55 || bestLag == 0) return 0;
    return audio.sampleRate / bestLag;
  }

  int? _estimateTempo(List<double> onset, int sampleRate, int hopSize) {
    if (onset.length < 8) return null;
    final minLag = math.max(1, (60 * sampleRate / (180 * hopSize)).round()).toInt();
    final maxLag = math.min(onset.length ~/ 2, (60 * sampleRate / (60 * hopSize)).round()).toInt();
    var bestLag = 0;
    var best = 0.0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      var score = 0.0;
      for (var i = lag; i < onset.length; i++) {
        score += onset[i] * onset[i - lag];
      }
      if (score > best) {
        best = score;
        bestLag = lag;
      }
    }
    if (bestLag == 0 || best == 0) return null;
    return (60 * sampleRate / (bestLag * hopSize)).round();
  }

  List<double> _normalize(List<double> values, int count) {
    if (values.isEmpty) return const [];
    final maximum = values.fold<double>(0, (a, b) => math.max(a, b).toDouble());
    return List<double>.generate(count, (i) {
      final index = ((i * values.length) / count).floor().clamp(0, values.length - 1);
      return maximum == 0 ? 0.0 : (values[index] / maximum).clamp(0, 1).toDouble();
    });
  }
}
