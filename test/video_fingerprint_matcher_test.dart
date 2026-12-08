import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/engines/video_fingerprint/video_fingerprint_matcher.dart';

const _queryHashes = <int>[
  2481040521166681822,
  4880369992648891948,
  3226200683373518969,
  3520017203409810661,
  9192217636921393138,
  4450634989933947153,
  5934398258710840539,
  4244764367355312216,
  7972171298250599964,
  2099648675662337713,
  15365003085712134,
  5757532099830372025,
];

const _unrelatedHashes = <int>[
  9020830910331916353,
  3391022212753878601,
  3132996626709895672,
  1939229251872872551,
  5314641426230746217,
  1841294784444903972,
  4736384707650493920,
  7556246360347617565,
  6285139964275825406,
  7359107394608352558,
  805665040042016606,
  8475418501836914779,
];

void main() {
  const matcher = VideoFingerprintMatcher();

  test('detects a short clip inside a longer reference with sampling drift', () {
    final query = [
      for (var i = 0; i < _queryHashes.length; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: _queryHashes[i]),
    ];
    final reference = [
      for (var i = 0; i < 30; i++)
        VideoFrameSignature(
          timeMs: i * 2050,
          hash: i >= 7 && i < 19
              ? _queryHashes[i - 7]
              : _unrelatedHashes[i % _unrelatedHashes.length],
        ),
    ];

    final result = matcher.compare(query: query, reference: reference);

    expect(result.isMatch, isTrue);
    expect(result.matches, 12);
    expect(result.confidence, 1);
    expect(result.offsetMs, closeTo(14625, 1000));
    expect(result.matchedQueryTimestampsMs, [for (var i = 0; i < 12; i++) i * 2000]);
    expect(result.matchedReferenceTimestampsMs, [for (var i = 7; i < 19; i++) i * 2050]);
  });

  test('indexes every hash within the configured Hamming radius', () {
    const indexedMatcher = VideoFingerprintMatcher(maxHammingDistance: 8);
    const differingBits = [0, 7, 14, 21, 28, 35, 42, 49];
    final query = [
      for (var i = 0; i < 12; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: 0x123456789abcdef0 ^ (i * 0x101010101010101)),
    ];
    final reference = [
      for (var i = 0; i < query.length; i++)
        VideoFrameSignature(
          timeMs: 5000 + i * 2000,
          hash: query[i].hash ^
              differingBits.fold<int>(0, (mask, bit) => mask | (1 << bit)),
        ),
    ];

    final result = indexedMatcher.compare(query: query, reference: reference);

    expect(result.isMatch, isTrue);
    expect(result.matches, query.length);
    expect(result.confidence, 1);
    expect(result.offsetMs, 5000);
  });

  test('handles the full 64-bit Hamming radius without band indexing', () {
    const permissiveMatcher = VideoFingerprintMatcher(maxHammingDistance: 64);
    final query = [
      const VideoFrameSignature(timeMs: 0, hash: 0),
    ];
    final reference = [
      const VideoFrameSignature(timeMs: 3000, hash: -1),
    ];

    final result = permissiveMatcher.compare(query: query, reference: reference);

    expect(result.matches, 1);
    expect(result.offsetMs, 3000);

    final repeated = [
      for (var i = 0; i < 6; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: 0),
    ];
    final staticResult = permissiveMatcher.compare(
      query: repeated,
      reference: repeated,
    );
    expect(staticResult.matches, 0);
  });

  test('preserves the longest ordered match when a closer pair is out of order', () {
    const orderedMatcher = VideoFingerprintMatcher(
      maxHammingDistance: 8,
      offsetToleranceMs: 1000,
    );
    const a = 0x123456789abcdef0;
    const b = 0x23456789abcdef01;
    const c = 0x3456789abcdef012;
    final query = [
      const VideoFrameSignature(timeMs: 0, hash: a),
      const VideoFrameSignature(timeMs: 1000, hash: b),
      const VideoFrameSignature(timeMs: 2000, hash: c),
    ];
    final reference = [
      const VideoFrameSignature(timeMs: 0, hash: a ^ 1),
      const VideoFrameSignature(timeMs: 900, hash: b),
      const VideoFrameSignature(timeMs: 1000, hash: a),
      const VideoFrameSignature(timeMs: 2000, hash: c),
    ];

    final result = orderedMatcher.compare(query: query, reference: reference);

    expect(result.matches, 3);
    expect(result.isMatch, isTrue);
    expect(result.matchedReferenceTimestampsMs, [0, 900, 2000]);
    expect(result.offsetMs, 0);
  });

  test('covers every configured Hamming radius from zero through 64 bits', () {
    for (final radius in [0, 1, 8, 16, 32, 63, 64]) {
      final mask = radius == 64 ? -1 : (1 << radius) - 1;
      final radiusMatcher = VideoFingerprintMatcher(
        maxHammingDistance: radius,
      );
      final query = [
        for (var i = 0; i < _queryHashes.length; i++)
          VideoFrameSignature(timeMs: i * 2000, hash: _queryHashes[i]),
      ];
      final reference = [
        for (var i = 0; i < _queryHashes.length; i++)
          VideoFrameSignature(
            timeMs: 4000 + i * 2000,
            hash: _queryHashes[i] ^ mask,
          ),
      ];

      final result = radiusMatcher.compare(
        query: query,
        reference: reference,
      );

      expect(result.matches, _queryHashes.length, reason: 'radius=$radius');
      expect(result.offsetMs, 4000, reason: 'radius=$radius');
    }
  });

  test('rejects unrelated frame signatures', () {
    final query = [
      for (var i = 0; i < _queryHashes.length; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: _queryHashes[i]),
    ];
    final reference = [
      for (var i = 0; i < _unrelatedHashes.length; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: _unrelatedHashes[i]),
    ];

    final result = matcher.compare(query: query, reference: reference);

    expect(result.isMatch, isFalse);
    expect(result.matches, 0);
  });

  test('ignores repeated static-frame hashes to reduce false positives', () {
    final query = [
      for (var i = 0; i < 20; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: 12345),
    ];
    final reference = [
      for (var i = 0; i < 20; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: 12345),
    ];

    final result = matcher.compare(query: query, reference: reference);

    expect(result.isMatch, isFalse);
    expect(result.matches, 0);
  });

  test('matches resized or re-encoded frames with small perceptual hash changes', () {
    final query = [
      for (var i = 0; i < _queryHashes.length; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: _queryHashes[i]),
    ];
    final reference = [
      for (var i = 0; i < _queryHashes.length; i++)
        VideoFrameSignature(
          timeMs: 5000 + i * 2000,
          hash: _queryHashes[i] ^ (1 << (i % 8)) ^ (1 << ((i + 3) % 8)),
        ),
    ];

    final result = matcher.compare(query: query, reference: reference);

    expect(result.isMatch, isTrue);
    expect(result.matches, _queryHashes.length);
    expect(result.confidence, 1);
    expect(result.offsetMs, 5000);
  });

  test('handles perceptual hashes with the high bit set', () {
    const highBitMatcher = VideoFingerprintMatcher(maxHammingDistance: 1);
    final query = [
      for (var i = 0; i < _queryHashes.length; i++)
        VideoFrameSignature(
          timeMs: i * 2000,
          hash: (1 << 63) | _queryHashes[i],
        ),
    ];
    final reference = [
      for (var i = 0; i < _queryHashes.length; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: _queryHashes[i]),
    ];

    final result = highBitMatcher.compare(query: query, reference: reference);

    expect(result.isMatch, isTrue);
    expect(result.matches, _queryHashes.length);
    expect(result.confidence, 1);
  });

  test('does not let two repeated frames create a 3-frame match', () {
    final query = [
      const VideoFrameSignature(timeMs: 0, hash: 0x12345678),
      const VideoFrameSignature(timeMs: 1000, hash: 0x12345678),
      const VideoFrameSignature(timeMs: 2000, hash: 0x87654321),
    ];
    final reference = [
      const VideoFrameSignature(timeMs: 4000, hash: 0x12345678),
      const VideoFrameSignature(timeMs: 5000, hash: 0x12345678),
      const VideoFrameSignature(timeMs: 6000, hash: 0x87654321),
    ];

    final result = matcher.compare(query: query, reference: reference);

    expect(result.matches, 1);
    expect(result.isMatch, isFalse);
  });

  test('rejects a very short static shot repeated across both clips', () {
    final query = [
      for (var i = 0; i < 3; i++)
        VideoFrameSignature(timeMs: i * 2000, hash: 0x12345678),
    ];
    final reference = [
      for (var i = 0; i < 3; i++)
        VideoFrameSignature(timeMs: 4000 + i * 2000, hash: 0x12345678),
    ];

    final result = matcher.compare(query: query, reference: reference);

    expect(result.isMatch, isFalse);
    expect(result.matches, 0);
  });
}
