import 'dart:math' as math;
import 'dart:ui' show Rect;
import 'dart:typed_data';

/// A small grayscale frame (about 320 px wide) used for live analysis.
class GrayFrame {
  GrayFrame(this.width, this.height, this.luma)
      : assert(luma.length == width * height);

  final int width;
  final int height;
  final Uint8List luma;

  /// Converts RGBA bytes to luminance (Rec. 601).
  factory GrayFrame.fromRgba(int width, int height, List<int> rgba) {
    final out = Uint8List(width * height);
    for (var i = 0, j = 0; i < out.length; i++, j += 4) {
      out[i] = ((rgba[j] * 299 + rgba[j + 1] * 587 + rgba[j + 2] * 114) ~/ 1000);
    }
    return GrayFrame(width, height, out);
  }

  /// A copy with brightness scaled by [factor] (simulated low light).
  GrayFrame dimmed(double factor) {
    final out = Uint8List(luma.length);
    for (var i = 0; i < luma.length; i++) {
      out[i] = (luma[i] * factor).round().clamp(0, 255);
    }
    return GrayFrame(width, height, out);
  }

  /// A copy shifted by ([dx], [dy]) pixels with edge clamping (simulated
  /// hand shake).
  GrayFrame shifted(int dx, int dy) {
    final out = Uint8List(luma.length);
    for (var y = 0; y < height; y++) {
      final sy = (y + dy).clamp(0, height - 1);
      for (var x = 0; x < width; x++) {
        final sx = (x + dx).clamp(0, width - 1);
        out[y * width + x] = luma[sy * width + sx];
      }
    }
    return GrayFrame(width, height, out);
  }

  /// A box-blurred copy (simulated out-of-focus capture).
  GrayFrame blurred([int radius = 3]) {
    var src = luma;
    for (var pass = 0; pass < 2; pass++) {
      final tmp = Uint8List(src.length);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          var sum = 0, n = 0;
          for (var k = -radius; k <= radius; k++) {
            final xx = pass == 0 ? (x + k).clamp(0, width - 1) : x;
            final yy = pass == 1 ? (y + k).clamp(0, height - 1) : y;
            sum += src[yy * width + xx];
            n++;
          }
          tmp[y * width + x] = sum ~/ n;
        }
      }
      src = tmp;
    }
    return GrayFrame(width, height, src);
  }
}

/// Raw measurements of one frame. Pure numbers; [QualityPolicy] turns them
/// into pass / advise decisions.
class FrameMetrics {
  const FrameMetrics({
    required this.sharpness,
    required this.brightness,
    required this.glare,
    required this.motion,
    required this.edgeDensity,
    required this.borderEdgeRatio,
  });

  /// Variance of the Laplacian over the central region. Higher is sharper.
  final double sharpness;

  /// Mean luminance, 0–255.
  final double brightness;

  /// Share of near-white pixels, 0–1.
  final double glare;

  /// Mean absolute difference from the previous frame, 0–255.
  final double motion;

  /// Mean gradient magnitude over the central region (text and detail).
  final double edgeDensity;

  /// Gradient energy along the frame border relative to the center. High
  /// values mean the subject is cut off at the edges.
  final double borderEdgeRatio;

  @override
  String toString() => 'sharp ${sharpness.toStringAsFixed(0)} · '
      'light ${brightness.toStringAsFixed(0)} · '
      'glare ${(glare * 100).toStringAsFixed(1)}% · '
      'motion ${motion.toStringAsFixed(1)} · '
      'edges ${edgeDensity.toStringAsFixed(1)} · '
      'border ${borderEdgeRatio.toStringAsFixed(2)}';
}

class QualityAnalyzer {
  const QualityAnalyzer();

  /// Sharpness (variance of the Laplacian) and mean luminance of one region of
  /// a frame, given as fractions of it: used on the barcode found by shape
  /// (R-C.119).
  ({double sharpness, double brightness}) regionStats(GrayFrame f, Rect norm) {
    final w = f.width, h = f.height, p = f.luma;
    final x0 = math.max(1, (norm.left * w).floor()), x1 = math.min(w - 1, (norm.right * w).ceil());
    final y0 = math.max(1, (norm.top * h).floor()), y1 = math.min(h - 1, (norm.bottom * h).ceil());
    var lapSum = 0.0, lapSq = 0.0, sum = 0.0, n = 0;
    for (var y = y0; y < y1; y++) {
      final row = y * w;
      for (var x = x0; x < x1; x++) {
        final c = p[row + x];
        final lap = (p[row + x - 1] + p[row + x + 1] + p[row - w + x] + p[row + w + x] - 4 * c).toDouble();
        lapSum += lap;
        lapSq += lap * lap;
        sum += c;
        n++;
      }
    }
    if (n == 0) return (sharpness: 0.0, brightness: 0.0);
    final mean = lapSum / n;
    return (sharpness: lapSq / n - mean * mean, brightness: sum / n);
  }

  FrameMetrics analyze(GrayFrame f, {GrayFrame? previous}) {
    final w = f.width, h = f.height, p = f.luma;

    // Central region: 15% margins.
    final x0 = (w * 0.15).round(), x1 = (w * 0.85).round();
    final y0 = (h * 0.15).round(), y1 = (h * 0.85).round();

    var lapSum = 0.0, lapSq = 0.0, lapN = 0;
    var gradCenter = 0.0, gradCenterN = 0;
    for (var y = math.max(1, y0); y < math.min(h - 1, y1); y++) {
      final row = y * w;
      for (var x = math.max(1, x0); x < math.min(w - 1, x1); x++) {
        final c = p[row + x];
        final lap = (p[row + x - 1] + p[row + x + 1] + p[row - w + x] + p[row + w + x] - 4 * c)
            .toDouble();
        lapSum += lap;
        lapSq += lap * lap;
        lapN++;
        final gx = (p[row + x + 1] - p[row + x - 1]).abs();
        final gy = (p[row + w + x] - p[row - w + x]).abs();
        gradCenter += gx + gy;
        gradCenterN++;
      }
    }
    final lapMean = lapN == 0 ? 0 : lapSum / lapN;
    final sharpness = lapN == 0 ? 0.0 : lapSq / lapN - lapMean * lapMean;
    final edgeDensity = gradCenterN == 0 ? 0.0 : gradCenter / gradCenterN;

    // Border strip: 4% of each side.
    final bw = math.max(2, (w * 0.04).round()), bh = math.max(2, (h * 0.04).round());
    var gradBorder = 0.0, gradBorderN = 0;
    for (var y = 1; y < h - 1; y++) {
      final row = y * w;
      final inBand = y < bh || y >= h - bh;
      for (var x = 1; x < w - 1; x++) {
        if (!inBand && x >= bw && x < w - bw) continue;
        final gx = (p[row + x + 1] - p[row + x - 1]).abs();
        final gy = (p[row + w + x] - p[row - w + x]).abs();
        gradBorder += gx + gy;
        gradBorderN++;
      }
    }
    final borderGrad = gradBorderN == 0 ? 0.0 : gradBorder / gradBorderN;

    var sum = 0, bright = 0;
    for (final v in p) {
      sum += v;
      if (v >= 250) bright++;
    }

    var motion = 0.0;
    if (previous != null && previous.width == w && previous.height == h) {
      var diff = 0, n = 0;
      for (var i = 0; i < p.length; i += 2) {
        diff += (p[i] - previous.luma[i]).abs();
        n++;
      }
      motion = diff / n;
    }

    return FrameMetrics(
      sharpness: sharpness,
      brightness: sum / p.length,
      glare: bright / p.length,
      motion: motion,
      edgeDensity: edgeDensity,
      borderEdgeRatio: edgeDensity == 0 ? 0 : borderGrad / edgeDensity,
    );
  }
}

/// Thresholds that turn [FrameMetrics] into decisions. Tuned from real
/// phone readings in the M0b spike; kept in one place for that reason.
class QualityPolicy {
  const QualityPolicy({
    this.minSharpness = 60,
    this.lowLightBrightness = 45,
    this.glareShare = 0.02,
    this.steadyMotion = 4,
    this.pageEdgeDensity = 10,
    this.cutOffBorderRatio = 0.9,
  });

  final double minSharpness;
  final double lowLightBrightness;
  final double glareShare;
  final double steadyMotion;
  final double pageEdgeDensity;
  final double cutOffBorderRatio;

  bool isSharp(FrameMetrics m) => m.sharpness >= minSharpness;
  bool isLowLight(FrameMetrics m) => m.brightness < lowLightBrightness;
  bool hasGlare(FrameMetrics m) => m.glare >= glareShare;
  bool isSteady(FrameMetrics m) => m.motion <= steadyMotion;
  bool hasText(FrameMetrics m) => m.edgeDensity >= pageEdgeDensity;
  bool isCutOff(FrameMetrics m) => m.borderEdgeRatio >= cutOffBorderRatio;
}
