import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Experimental camera-image fingerprint feature extraction.
///
/// Implements local contrast normalization, ridge orientation estimation,
/// adaptive binarization, Zhang-Suen thinning and crossing-number minutiae.
/// This is not a certified biometric matcher or sensor-grade template.
class FingerprintFeatureExtractor {
  static const String algorithmVersion = 'camera-minutiae-v1';

  static Map<String, Object?> extract(img.Image source) {
    final originalWidth = source.width;
    final originalHeight = source.height;
    if (originalWidth < 96 || originalHeight < 96) {
      throw const FormatException('Fingerprint image is too small.');
    }
    // Bound processing cost on high-resolution mobile camera images while
    // retaining the original lossless thumb image for agreement/PDF display.
    const maxAnalysisDimension = 1000;
    final scale = math.min(
      1.0,
      maxAnalysisDimension / math.max(originalWidth, originalHeight),
    );
    final analysis = scale < 1
        ? img.copyResize(
            source,
            width: math.max(96, (originalWidth * scale).round()).toInt(),
            height: math.max(96, (originalHeight * scale).round()).toInt(),
            interpolation: img.Interpolation.average,
          )
        : source;
    final width = analysis.width;
    final height = analysis.height;

    final gray = Uint8List(width * height);
    final validMask = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final index = y * width + x;
        final p = analysis.getPixel(x, y);
        if (p.a < 128) {
          // Ignore transparent segmentation background instead of treating it
          // as a black ridge region.
          gray[index] = 255;
          continue;
        }
        validMask[index] = 1;
        gray[index] =
            (p.r * .299 + p.g * .587 + p.b * .114).round().clamp(0, 255).toInt();
      }
    }

    // Local mean/variance normalization and adaptive thresholding.
    final binary = Uint8List(width * height);
    const radius = 7;
    var foreground = 0;
    var valid = 0;
    for (var y = radius; y < height - radius; y++) {
      for (var x = radius; x < width - radius; x++) {
        final centerIndex = y * width + x;
        if (validMask[centerIndex] == 0) continue;
        var sum = 0.0;
        var sum2 = 0.0;
        var sampleCount = 0;
        for (var oy = -radius; oy <= radius; oy += 2) {
          for (var ox = -radius; ox <= radius; ox += 2) {
            final sampleIndex = (y + oy) * width + x + ox;
            if (validMask[sampleIndex] == 0) continue;
            final v = gray[sampleIndex].toDouble();
            sum += v;
            sum2 += v * v;
            sampleCount++;
          }
        }
        if (sampleCount < 32) continue;
        final mean = sum / sampleCount;
        final variance = math.max(0.0, sum2 / sampleCount - mean * mean);
        final std = math.sqrt(variance);
        if (std < 7) continue;
        final threshold = mean - math.min(10.0, std * .12);
        if (gray[centerIndex] < threshold) {
          binary[centerIndex] = 1;
          foreground++;
        }
        valid++;
      }
    }
    final foregroundRatio = valid == 0 ? 0.0 : foreground / valid;
    if (foregroundRatio < .12 || foregroundRatio > .72) {
      throw const FormatException('Fingerprint contrast is insufficient. Recapture with better lighting.');
    }

    _thin(binary, width, height);

    final minutiae = <Map<String, Object?>>[];
    for (var y = 2; y < height - 2; y++) {
      for (var x = 2; x < width - 2; x++) {
        final index = y * width + x;
        if (binary[index] == 0) continue;
        var fullyVisible = true;
        for (var oy = -3; oy <= 3 && fullyVisible; oy++) {
          for (var ox = -3; ox <= 3; ox++) {
            if (validMask[(y + oy) * width + x + ox] == 0) {
              fullyVisible = false;
              break;
            }
          }
        }
        if (!fullyVisible) continue;
        final neighbors = <int>[
          binary[(y - 1) * width + x],
          binary[(y - 1) * width + x + 1],
          binary[y * width + x + 1],
          binary[(y + 1) * width + x + 1],
          binary[(y + 1) * width + x],
          binary[(y + 1) * width + x - 1],
          binary[y * width + x - 1],
          binary[(y - 1) * width + x - 1],
        ];
        var transitions = 0;
        for (var i = 0; i < 8; i++) {
          if (neighbors[i] == 0 && neighbors[(i + 1) % 8] == 1) {
            transitions++;
          }
        }
        if (transitions != 1 && transitions != 3) continue;
        // Remove border artefacts and minutiae clustered too closely.
        if (minutiae.any((m) {
          final dx = (m['x'] as int) - x;
          final dy = (m['y'] as int) - y;
          return dx * dx + dy * dy < 36;
        })) continue;
        final angle = _ridgeAngle(gray, width, height, x, y);
        minutiae.add({
          'x': x,
          'y': y,
          'type': transitions == 1 ? 'ending' : 'bifurcation',
          'angle': double.parse(angle.toStringAsFixed(4)),
        });
        if (minutiae.length >= 120) break;
      }
      if (minutiae.length >= 120) break;
    }

    final orientation = <List<double>>[];
    const cell = 24;
    for (var top = 0; top + cell < height; top += cell) {
      final row = <double>[];
      for (var left = 0; left + cell < width; left += cell) {
        var gx = 0.0;
        var gy = 0.0;
        for (var y = top + 1; y < top + cell - 1; y += 2) {
          for (var x = left + 1; x < left + cell - 1; x += 2) {
            final i = y * width + x;
            if (validMask[i] == 0 ||
                validMask[i + 1] == 0 || validMask[i - 1] == 0 ||
                validMask[i + width] == 0 || validMask[i - width] == 0) {
              continue;
            }
            final dx = gray[i + 1] - gray[i - 1];
            final dy = gray[i + width] - gray[i - width];
            gx += 2 * dx * dy;
            gy += dx * dx - dy * dy;
          }
        }
        row.add(.5 * math.atan2(gx, gy));
      }
      orientation.add(row);
    }

    final count = minutiae.length;
    final occupiedRegions = <int>{};
    for (final point in minutiae) {
      final regionX = (((point['x'] as int) / width) * 3).floor().clamp(0, 2).toInt();
      final regionY = (((point['y'] as int) / height) * 3).floor().clamp(0, 2).toInt();
      occupiedRegions.add(regionY * 3 + regionX);
    }
    final featureScore = (count / 36 * 50).clamp(0.0, 50.0);
    final distributionScore = occupiedRegions.length / 9 * 25;
    final foregroundScore =
        (1 - (foregroundRatio - .42).abs() / .42).clamp(0.0, 1.0) * 25;
    final quality = (featureScore + distributionScore + foregroundScore)
        .round()
        .clamp(0, 100);
    if (count < 8) {
      throw const FormatException('Too few reliable ridge features. Clean and recapture your thumb.');
    }
    return {
      'algorithm': algorithmVersion,
      'width': width,
      'height': height,
      'source_width': originalWidth,
      'source_height': originalHeight,
      'quality_score': quality,
      'quality_factors': {
        'feature_score': featureScore.round(),
        'distribution_score': distributionScore.round(),
        'foreground_score': foregroundScore.round(),
        'occupied_regions': occupiedRegions.length,
      },
      'quality_band': quality >= 65 ? 'good' : (quality >= 40 ? 'fair' : 'low'),
      'minutiae_count': count,
      'minutiae': minutiae,
      'ridge_orientation_grid': orientation,
      'foreground_ratio': double.parse(foregroundRatio.toStringAsFixed(4)),
      'template_type': 'experimental_camera_image',
      'verification_status': 'not_certified',
    };
  }

  static double _ridgeAngle(
      Uint8List gray, int width, int height, int x, int y) {
    var gx = 0.0;
    var gy = 0.0;
    for (var oy = -2; oy <= 2; oy++) {
      for (var ox = -2; ox <= 2; ox++) {
        final i = (y + oy) * width + x + ox;
        final dx = gray[i + 1] - gray[i - 1];
        final dy = gray[i + width] - gray[i - width];
        gx += 2 * dx * dy;
        gy += dx * dx - dy * dy;
      }
    }
    return .5 * math.atan2(gx, gy);
  }

  static void _thin(Uint8List image, int width, int height) {
    var changed = true;
    var iterations = 0;
    while (changed && iterations < 32) {
      changed = false;
      iterations++;
      for (var phase = 0; phase < 2; phase++) {
        final remove = <int>[];
        for (var y = 1; y < height - 1; y++) {
          for (var x = 1; x < width - 1; x++) {
            final i = y * width + x;
            if (image[i] == 0) continue;
            final p = <int>[
              image[(y - 1) * width + x],
              image[(y - 1) * width + x + 1],
              image[y * width + x + 1],
              image[(y + 1) * width + x + 1],
              image[(y + 1) * width + x],
              image[(y + 1) * width + x - 1],
              image[y * width + x - 1],
              image[(y - 1) * width + x - 1],
            ];
            final n = p.reduce((a, b) => a + b);
            if (n < 2 || n > 6) continue;
            var transitions = 0;
            for (var k = 0; k < 8; k++) {
              if (p[k] == 0 && p[(k + 1) % 8] == 1) transitions++;
            }
            if (transitions != 1) continue;
            final condition = phase == 0
                ? p[0] * p[2] * p[4] == 0 && p[2] * p[4] * p[6] == 0
                : p[0] * p[2] * p[6] == 0 && p[0] * p[4] * p[6] == 0;
            if (condition) remove.add(i);
          }
        }
        if (remove.isNotEmpty) changed = true;
        for (final i in remove) {
          image[i] = 0;
        }
      }
    }
  }

  /// Rotation- and translation-tolerant experimental descriptor comparison.
  /// It is a camera-image similarity estimate, never proof of identity.
  static Map<String, Object?> compareDetailed(
    Map<String, Object?> a,
    Map<String, Object?> b,
  ) {
    final rawA = a['minutiae'];
    final rawB = b['minutiae'];
    if (rawA is! List || rawB is! List || rawA.length < 6 || rawB.length < 6) {
      return {
        'status': 'unable_to_verify',
        'similarity': 0.0,
        'matched_minutiae': 0,
        'reason': 'Not enough fingerprint features in one or both captures.',
      };
    }
    final pointsA = _normalisedDescriptors(a, rawA);
    final pointsB = _normalisedDescriptors(b, rawB);
    if (pointsA.length < 6 || pointsB.length < 6) {
      return {
        'status': 'unable_to_verify',
        'similarity': 0.0,
        'matched_minutiae': 0,
        'reason': 'Fingerprint feature data is incomplete.',
      };
    }

    final usedB = <int>{};
    var matched = 0;
    for (final descriptorA in pointsA) {
      var bestIndex = -1;
      var bestScore = 0.0;
      for (var j = 0; j < pointsB.length; j++) {
        if (usedB.contains(j)) continue;
        final descriptorB = pointsB[j];
        if (descriptorA['type'] != descriptorB['type']) continue;
        final neighborsA = descriptorA['neighbors'] as List<Map<String, Object?>>;
        final neighborsB = descriptorB['neighbors'] as List<Map<String, Object?>>;
        final common = math.min(neighborsA.length, neighborsB.length);
        if (common < 3) continue;
        var compatible = 0;
        for (var k = 0; k < common; k++) {
          final na = neighborsA[k];
          final nb = neighborsB[k];
          if (na['type'] != nb['type']) continue;
          final distanceDelta =
              ((na['distance'] as double) - (nb['distance'] as double)).abs();
          final angleA = na['relative_angle'] as double;
          final angleB = nb['relative_angle'] as double;
          var angleDelta = (angleA - angleB).abs();
          angleDelta = math.min(angleDelta, math.pi - angleDelta);
          if (distanceDelta <= .025 && angleDelta <= .38) compatible++;
        }
        final score = compatible / common;
        if (score > bestScore) {
          bestScore = score;
          bestIndex = j;
        }
      }
      if (bestIndex >= 0 && bestScore >= .65) {
        usedB.add(bestIndex);
        matched++;
      }
    }

    final denominator = math.max(pointsA.length, pointsB.length);
    final similarity = denominator == 0 ? 0.0 : matched / denominator;
    final isMatch = matched >= 6 && similarity >= .42;
    return {
      'status': isMatch ? 'match' : 'no_match',
      'similarity': double.parse(similarity.toStringAsFixed(4)),
      'matched_minutiae': matched,
      'features_a': pointsA.length,
      'features_b': pointsB.length,
      'matcher': 'rotation_translation_invariant_local_descriptors_v1',
      'reason': isMatch
          ? 'Sufficient local ridge-feature agreement.'
          : 'The captured ridge features did not reach the experimental match threshold.',
    };
  }

  static List<Map<String, Object?>> _normalisedDescriptors(
    Map<String, Object?> template,
    List rawPoints,
  ) {
    final width = (template['width'] as num?)?.toDouble() ?? 0;
    final height = (template['height'] as num?)?.toDouble() ?? 0;
    final diagonal = math.sqrt(width * width + height * height);
    if (diagonal <= 0) return [];
    final points = rawPoints.whereType<Map>().where((p) =>
      p['x'] is num && p['y'] is num && p['angle'] is num &&
      (p['type'] == 'ending' || p['type'] == 'bifurcation')).toList();
    final result = <Map<String, Object?>>[];
    for (final point in points) {
      final x = (point['x'] as num).toDouble();
      final y = (point['y'] as num).toDouble();
      final angle = (point['angle'] as num).toDouble();
      final neighbors = <Map<String, Object?>>[];
      for (final other in points) {
        if (identical(point, other)) continue;
        final dx = (other['x'] as num).toDouble() - x;
        final dy = (other['y'] as num).toDouble() - y;
        final distance = math.sqrt(dx * dx + dy * dy) / diagonal;
        if (distance <= .24) {
          var relativeAngle = (math.atan2(dy, dx) - angle) % math.pi;
          if (relativeAngle < 0) relativeAngle += math.pi;
          neighbors.add({
            'type': other['type'],
            'distance': distance,
            'relative_angle': relativeAngle,
          });
        }
      }
      neighbors.sort((left, right) =>
        (left['distance'] as double).compareTo(right['distance'] as double));
      result.add({
        'type': point['type'],
        'neighbors': neighbors.take(5).toList(),
      });
    }
    return result;
  }

  /// Compatibility score for existing callers.
  static double compare(Map<String, Object?> a, Map<String, Object?> b) =>
      (compareDetailed(a, b)['similarity'] as num).toDouble();
}
