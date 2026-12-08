import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/engines/audio_fingerprint/audio_fingerprint_matcher.dart';

void main() {
  const matcher = AudioFingerprintMatcher();

  test('finds a matching excerpt at a positive time offset', () {
    final reference = _artifact([
      for (var i = 0; i < 24; i++) (i, 20 + (i % 7)),
    ]);
    final query = _artifact([
      for (var i = 0; i < 16; i++) (i, 20 + (i % 7)),
    ]);

    final result = matcher.compare(query: query, reference: _shift(reference, 5));

    expect(result.isMatch, isTrue);
    expect(result.matchedLandmarks, greaterThanOrEqualTo(8));
    expect(result.offsetFrames, 5);
    expect(result.queryCoverage, 1);
    expect(result.matchedQueryTimestampsMs, hasLength(16));
    expect(result.matchedReferenceTimestampsMs, hasLength(16));
    expect(result.matchedQueryTimestampsMs.first, 93);
    expect(result.matchedReferenceTimestampsMs.first, 557);
    expect(
      result.matchedReferenceTimestampsMs.first -
          result.matchedQueryTimestampsMs.first,
      result.offsetMs,
    );
  });

  test('recognizes a short query excerpt inside a much longer reference', () {
    final query = _artifact([
      for (var frame = 0; frame < 20; frame++) (frame, 20 + (frame % 7)),
    ]);
    final reference = _artifact([
      for (var frame = 0; frame < 1000; frame++) (frame, 100 + (frame % 13)),
      for (var frame = 0; frame < 20; frame++) (500 + frame, 20 + (frame % 7)),
    ]);
    final result = matcher.compare(query: query, reference: reference);
    expect(result.isMatch, isTrue);
    expect(result.offsetFrames, 500);
    expect(result.queryCoverage, 1);
    expect(result.referenceCoverage, lessThan(0.05));
    expect(result.confidence, 1);
  });

  test('rejects a repetitive single-frequency tone even when offsets align', () {
    final tone = _artifact([
      for (var i = 0; i < 30; i++) (i, 42),
    ]);

    final result = matcher.compare(query: tone, reference: _shift(tone, 7));

    expect(result.matchedLandmarks, 0);
    expect(result.matchedFrames, 0);
    expect(result.matchedFrequencyBins, 0);
    expect(result.isMatch, isFalse);
  });

  test('suppresses dominant bins across a stationary three-tone signal', () {
    final tone = _artifact([
      for (var frame = 0; frame < 40; frame++)
        for (var bin in [41, 67, 93]) (frame, bin),
    ]);
    final result = matcher.compare(query: tone, reference: _shift(tone, 6));
    expect(result.isMatch, isFalse);
    expect(result.matchedLandmarks, 0);
    expect(result.queryLandmarks, 120);
    expect(result.referenceLandmarks, 120);
  });

  test('rejects matches with only two distinct frequency bins', () {
    final narrowBand = _artifact([
      for (var i = 0; i < 20; i++) (i, 40 + (i % 2)),
    ]);

    final result = matcher.compare(
      query: narrowBand,
      reference: _shift(narrowBand, 4),
    );

    expect(result.matchedLandmarks, 20);
    expect(result.matchedFrequencyBins, 2);
    expect(result.independentFrequencyBins, 1);
    expect(result.isMatch, isFalse);
  });

  test('does not let bins repeated in most short-clip frames create a match', () {
    final query = _artifact([
      for (final bin in [10, 20, 30, 40, 50]) (0, bin),
      for (final bin in [10, 20, 30, 40, 50]) (1, bin),
      for (final bin in [10, 60, 70, 80, 90]) (2, bin),
    ]);
    final reference = _shift(query, 5);

    final result = matcher.compare(query: query, reference: reference);

    expect(result.isMatch, isFalse);
    expect(result.matchedLandmarks, lessThan(8));
  });

  test('ignores weak side-lobes that would otherwise create a false match', () {
    final query = _artifactWithStrengths([
      for (var frame = 0; frame < 12; frame++) (frame, 100 + frame, 10000),
      for (final frame in [0, 3, 6, 9])
        for (final bin in [40, 60, 80]) (frame, bin, 1000),
    ]);
    final reference = _artifactWithStrengths([
      for (var frame = 0; frame < 12; frame++) (frame + 5, 200 + frame, 10000),
      for (final frame in [0, 3, 6, 9])
        for (final bin in [40, 60, 80]) (frame + 5, bin, 1000),
    ]);

    final result = matcher.compare(query: query, reference: reference);

    expect(result.matchedLandmarks, 0);
    expect(result.isMatch, isFalse);
  });

  test('does not report a match for unrelated frequency landmarks', () {
    final a = _artifact([
      for (var i = 0; i < 20; i++) (i, 10 + (i % 4)),
    ]);
    final b = _artifact([
      for (var i = 0; i < 20; i++) (i, 100 + (i % 4)),
    ]);

    final result = matcher.compare(query: a, reference: b);

    expect(result.isMatch, isFalse);
    expect(result.confidence, 0);
  });

  test('bounds matching work for large fingerprints while preserving excerpt offsets', () {
    final longReference = _artifact([
      for (var frame = 0; frame < 30000; frame++) (frame, frame % 100),
    ]);
    final longQuery = _artifact([
      for (var frame = 0; frame < 30000; frame++) (frame, frame % 100),
    ]);
    final result = matcher.compare(
      query: longQuery,
      reference: _shift(longReference, 5),
    );
    expect(result.isMatch, isTrue);
    expect(result.offsetFrames, 5);
    expect(result.queryLandmarks, 30000);
    expect(result.referenceLandmarks, 30000);
    expect(result.matchedLandmarks, lessThanOrEqualTo(AudioFingerprintMatcher.maxQueryRecords));
    expect(result.queryCoverage, greaterThan(0.8));
    expect(result.confidence, result.queryCoverage);
    expect(result.independentFrequencyBins, greaterThanOrEqualTo(3));
  });

  test('cancellable isolate matcher returns the same match result', () async {
    final reference = _artifact([
      for (var i = 0; i < 24; i++) (i, 20 + (i % 7)),
    ]);
    final query = _artifact([
      for (var i = 0; i < 16; i++) (i, 20 + (i % 7)),
    ]);

    final result = await matcher.compareCancellable(
      query: query,
      reference: _shift(reference, 5),
    );

    expect(result.isMatch, isTrue);
    expect(result.offsetFrames, 5);
    expect(result.queryCoverage, 1);
  });

  test('cancellable isolate matcher stops when cancellation is requested', () async {
    final heavyArtifact = Uint8List(800000);
    final data = ByteData.sublistView(heavyArtifact);
    for (var index = 0; index < heavyArtifact.length ~/ 8; index++) {
      data.setUint32(index * 8, index, Endian.little);
      data.setUint16(index * 8 + 4, index % 100, Endian.little);
      data.setUint16(index * 8 + 6, 1000, Endian.little);
    }
    var checks = 0;
    await expectLater(
      matcher.compareCancellable(
        query: heavyArtifact,
        reference: heavyArtifact,
        shouldCancel: () async {
          checks++;
          return checks >= 2;
        },
      ),
      throwsA(isA<AudioFingerprintMatchCancelled>()),
    );
    expect(checks, greaterThanOrEqualTo(2));
  });

  test('rejects malformed fingerprint artifacts', () {
    expect(
      () => matcher.compare(
        query: Uint8List.fromList([1, 2, 3]),
        reference: Uint8List(8),
      ),
      throwsFormatException,
    );
  });

  test('empty artifacts return a non-match', () {
    final result = matcher.compare(
      query: Uint8List(0),
      reference: Uint8List(0),
    );
    expect(result.isMatch, isFalse);
    expect(result.confidence, 0);
  });
}

Uint8List _artifact(List<(int, int)> landmarks) {
  final bytes = Uint8List(landmarks.length * 8);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < landmarks.length; i++) {
    data.setUint32(i * 8, landmarks[i].$1, Endian.little);
    data.setUint16(i * 8 + 4, landmarks[i].$2, Endian.little);
    data.setUint16(i * 8 + 6, 1000, Endian.little);
  }
  return bytes;
}

Uint8List _shift(Uint8List source, int frames) {
  final shifted = Uint8List.fromList(source);
  final data = ByteData.sublistView(shifted);
  for (var offset = 0; offset < shifted.length; offset += 8) {
    data.setUint32(
      offset,
      data.getUint32(offset, Endian.little) + frames,
      Endian.little,
    );
  }
  return shifted;
}


Uint8List _artifactWithStrengths(List<(int, int, int)> landmarks) {
  final bytes = Uint8List(landmarks.length * 8);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < landmarks.length; i++) {
    data.setUint32(i * 8, landmarks[i].$1, Endian.little);
    data.setUint16(i * 8 + 4, landmarks[i].$2, Endian.little);
    data.setUint16(i * 8 + 6, landmarks[i].$3, Endian.little);
  }
  return bytes;
}
