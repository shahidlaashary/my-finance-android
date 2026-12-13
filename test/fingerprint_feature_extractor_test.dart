import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/services/fingerprint_feature_extractor.dart';

Map<String, Object?> _template(List<Map<String, Object?>> points) => {
  'algorithm': FingerprintFeatureExtractor.algorithmVersion,
  'width': 400,
  'height': 500,
  'minutiae': points,
};

void main() {
  const basePoints = <Map<String, Object?>>[
    {'x': 55, 'y': 70, 'type': 'ending', 'angle': .10},
    {'x': 120, 'y': 48, 'type': 'bifurcation', 'angle': .32},
    {'x': 185, 'y': 82, 'type': 'ending', 'angle': .55},
    {'x': 260, 'y': 55, 'type': 'ending', 'angle': .78},
    {'x': 325, 'y': 112, 'type': 'bifurcation', 'angle': 1.02},
    {'x': 80, 'y': 190, 'type': 'bifurcation', 'angle': 1.24},
    {'x': 155, 'y': 168, 'type': 'ending', 'angle': 1.46},
    {'x': 235, 'y': 205, 'type': 'bifurcation', 'angle': 1.68},
    {'x': 315, 'y': 235, 'type': 'ending', 'angle': 1.90},
    {'x': 125, 'y': 300, 'type': 'ending', 'angle': 2.12},
    {'x': 225, 'y': 325, 'type': 'bifurcation', 'angle': 2.34},
    {'x': 310, 'y': 360, 'type': 'ending', 'angle': 2.56},
  ];

  test('same fingerprint local descriptors tolerate translation and rotation', () {
    const rotation = .28;
    final cosR = math.cos(rotation);
    final sinR = math.sin(rotation);
    final transformed = basePoints.map((point) {
      final x = (point['x'] as int).toDouble() - 200;
      final y = (point['y'] as int).toDouble() - 200;
      return <String, Object?>{
        'x': (x * cosR - y * sinR + 220).round(),
        'y': (x * sinR + y * cosR + 220).round(),
        'type': point['type'],
        'angle': (point['angle'] as double) + rotation,
      };
    }).toList();

    final result = FingerprintFeatureExtractor.compareDetailed(
      _template(basePoints),
      _template(transformed),
    );

    expect(result['status'], 'match');
    expect(result['matched_minutiae'], greaterThanOrEqualTo(6));
  });

  test('unrelated fingerprint feature layout does not match', () {
    final unrelated = List.generate(12, (index) => <String, Object?>{
      'x': 30 + ((index * 73) % 330),
      'y': 35 + ((index * 117 + 41) % 390),
      'type': index.isEven ? 'bifurcation' : 'ending',
      'angle': ((index * 0.71) % math.pi),
    });

    final result = FingerprintFeatureExtractor.compareDetailed(
      _template(basePoints),
      _template(unrelated),
    );

    expect(result['status'], isNot('match'));
  });

  test('insufficient features return unable to verify', () {
    final result = FingerprintFeatureExtractor.compareDetailed(
      _template(basePoints.take(4).toList()),
      _template(basePoints),
    );

    expect(result['status'], 'unable_to_verify');
    expect(result['similarity'], 0.0);
  });
}
