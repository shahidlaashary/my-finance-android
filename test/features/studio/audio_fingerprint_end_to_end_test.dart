import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/engines/audio_fingerprint/audio_fingerprint_contracts.dart';
import 'package:my_finance/modules/studio/engines/audio_fingerprint/audio_fingerprint_matcher.dart';
import 'package:my_finance/modules/studio/engines/audio_fingerprint/spectral_landmark_fingerprint.dart';

void main() {
  test('matches generated audio landmarks inside a longer recording', () async {
    const sampleRate = 11025;
    const blockSamples = 10240;
    const prefixSamples = 50 * 1024;
    const querySamples = 20 * blockSamples;
    const suffixSamples = 20 * 1024;
    const frequencyBins = [
      30, 50, 70, 90, 110, 130, 150, 170, 190, 210,
      230, 250, 270, 290, 310, 330, 350, 370, 390, 410,
    ];

    Float32List tone(int count, int bin) {
      final result = Float32List(count);
      final frequency = bin * sampleRate / 2048;
      for (var i = 0; i < count; i++) {
        result[i] = 0.8 * math.sin(2 * math.pi * frequency * i / sampleRate);
      }
      return result;
    }

    final querySamplesBuffer = Float32List(querySamples);
    for (var block = 0; block < frequencyBins.length; block++) {
      final samples = tone(blockSamples, frequencyBins[block]);
      querySamplesBuffer.setRange(
        block * blockSamples,
        (block + 1) * blockSamples,
        samples,
      );
    }
    final prefix = tone(prefixSamples, 90);
    final suffix = tone(suffixSamples, 95);
    final referenceSamples = Float32List(
      prefix.length + querySamplesBuffer.length + suffix.length,
    )
      ..setRange(0, prefix.length, prefix)
      ..setRange(
        prefix.length,
        prefix.length + querySamplesBuffer.length,
        querySamplesBuffer,
      )
      ..setRange(
        prefix.length + querySamplesBuffer.length,
        prefix.length + querySamplesBuffer.length + suffix.length,
        suffix,
      );

    const fingerprint = SpectralLandmarkFingerprint();
    final query = await fingerprint.generate(DecodedAudio(
      samples: querySamplesBuffer,
      sampleRate: sampleRate,
      channels: 1,
    ));
    final reference = await fingerprint.generate(DecodedAudio(
      samples: referenceSamples,
      sampleRate: sampleRate,
      channels: 1,
    ));
    final reorderedSamples = Float32List(querySamples);
    for (var block = 0; block < frequencyBins.length; block++) {
      final samples = tone(
        blockSamples,
        frequencyBins[frequencyBins.length - block - 1],
      );
      reorderedSamples.setRange(
        block * blockSamples,
        (block + 1) * blockSamples,
        samples,
      );
    }
    final reorderedQuery = await fingerprint.generate(DecodedAudio(
      samples: reorderedSamples,
      sampleRate: sampleRate,
      channels: 1,
    ));

    final matcher = const AudioFingerprintMatcher(
      sampleRate: sampleRate,
    );
    final result = matcher.compare(
      query: query.bytes,
      reference: reference.bytes,
    );
    final reorderedResult = matcher.compare(
      query: reorderedQuery.bytes,
      reference: reference.bytes,
    );

    expect(query.bytes, isNotEmpty);
    expect(reference.bytes, isNotEmpty);
    expect(result.isMatch, isTrue);
    expect(result.offsetFrames, prefixSamples ~/ 1024);
    expect(result.queryCoverage, greaterThan(0.9));
    expect(result.matchedFrequencyBins, greaterThanOrEqualTo(3));
    expect(result.independentFrequencyBins, greaterThanOrEqualTo(3));
    expect(result.matchedFrames, greaterThanOrEqualTo(3));
    print('REORDERED: matched=${reorderedResult.matchedLandmarks}, frames=${reorderedResult.matchedFrames}, bins=${reorderedResult.matchedFrequencyBins}, independent=${reorderedResult.independentFrequencyBins}, coverage=${reorderedResult.queryCoverage}, offset=${reorderedResult.offsetFrames}');
    expect(reorderedResult.isMatch, isFalse);
    expect(reorderedResult.independentFrequencyBins, lessThan(3));
  });
}
