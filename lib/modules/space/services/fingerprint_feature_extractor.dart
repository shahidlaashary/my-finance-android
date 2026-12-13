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
    final width = source.width;
    final height = source.height;
    if (width < 96 || height < 96) {
      throw const FormatException('Fingerprint image is too small.');
    }

    final gray = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final p = source.getPixel(x, y);
        gray[y * width + x] =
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
        var sum = 0.0;
        var sum2 = 0.0;
        for (var oy = -radius; oy <= radius; oy += 2) {
          for (var ox = -radius; ox <= radius; ox += 2) {
            final v = gray[(y + oy) * width + x + ox].toDouble();
            sum += v;
            sum2 += v * v;
          }
        }
        final count = 64.0;
        final mean = sum / count;
        final variance = math.max(0.0, sum2 / count - mean * mean);
        final std = math.sqrt(variance);
        if (std < 7) continue;
        final threshold = mean - math.min(10.0, std * .12);
        if (gray[y * width + x] < threshold) {
          binary[y * width + x] = 1;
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
    final quality = (count / 36 * 100).clamp(0, 100).round();
    if (count < 8) {
      throw const FormatException('Too few reliable ridge features. Clean and recapture your thumb.');
    }
    return {
      'algorithm': algorithmVersion,
      'width': width,
      'height': height,
      'quality_score': quality,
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

  /// Experimental similarity of two extracted templates; not identity proof.
  static double compare(Map<String, Object?> a, Map<String, Object?> b) {
    final aa = a['minutiae'];
    final bb = b['minutiae'];
    if (aa is! List || bb is! List || aa.isEmpty || bb.isEmpty) return 0;
    final pointsA = aa.whereType<Map>().toList();
    final pointsB = bb.whereType<Map>().toList();
    var matched = 0;
    for (final p in pointsA) {
      final x = (p['x'] as num).toDouble();
      final y = (p['y'] as num).toDouble();
      final angle = (p['angle'] as num).toDouble();
      final found = pointsB.any((q) {
        if (p['type'] != q['type']) return false;
        final dx = x - (q['x'] as num).toDouble();
        final dy = y - (q['y'] as num).toDouble();
        var da = (angle - (q['angle'] as num).toDouble()).abs();
        da = math.min(da, math.pi - da);
        return dx * dx + dy * dy <= 64 && da <= .35;
      });
      if (found) matched++;
    }
    return matched / math.max(pointsA.length, pointsB.length);
  }
}
