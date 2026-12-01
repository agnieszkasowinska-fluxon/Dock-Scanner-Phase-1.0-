import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import '../quality/quality_analyzer.dart';

/// A barcode found by shape: its four corners as fractions of the frame, in
/// order top-left, top-right, bottom-right, bottom-left of the barcode itself
/// (so a rotated code gives a rotated box), and the angle of its bars' normal.
class BarcodeShape {
  const BarcodeShape(this.corners, {this.angle = 0});

  factory BarcodeShape.fromRect(Rect r) => BarcodeShape([
    r.topLeft,
    r.topRight,
    r.bottomRight,
    r.bottomLeft,
  ]);

  final List<Offset> corners;

  /// Rotation of the code from upright, in radians (0 for an upright code).
  final double angle;

  /// The smallest upright rectangle around the corners.
  Rect get bounds {
    var l = corners.first.dx, r = l, t = corners.first.dy, b = t;
    for (final c in corners) {
      l = math.min(l, c.dx);
      r = math.max(r, c.dx);
      t = math.min(t, c.dy);
      b = math.max(b, c.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  @override
  String toString() => 'BarcodeShape($bounds, angle ${angle.toStringAsFixed(2)})';
}

/// Finds a barcode-like region in a grayscale frame by shape: a dense block
/// of vertical edges (parallel bars) where horizontal edges are rare. It does
/// not read the code, so it works at the low resolution of live frames and
/// only drives the on-screen brackets and the "centre it" guidance.
class BarcodeShapeDetector {
  const BarcodeShapeDetector();

  /// Cell size in frame pixels.
  static const _cell = 4;

  /// The barcode as fractions of the frame (0..1), or null when nothing
  /// barcode-shaped is in view. An upright code is found first; failing that
  /// the frame is searched for bars at any angle (R-C.119).
  BarcodeShape? detect(GrayFrame f) {
    final upright = _detectUpright(f);
    if (upright != null) return BarcodeShape.fromRect(upright);
    return _detectRotated(f);
  }

  Rect? _detectUpright(GrayFrame f) {
    final w = f.width, h = f.height, p = f.luma;
    final cols = w ~/ _cell, rows = h ~/ _cell;
    if (cols < 8 || rows < 8) return null;

    // Vertical-edge strength minus horizontal-edge strength, per cell.
    final score = Float32List(cols * rows);
    var peak = 0.0;
    for (var cy = 0; cy < rows; cy++) {
      for (var cx = 0; cx < cols; cx++) {
        var sum = 0.0;
        for (var y = cy * _cell; y < (cy + 1) * _cell; y++) {
          if (y < 1 || y >= h - 1) continue;
          for (var x = cx * _cell; x < (cx + 1) * _cell; x++) {
            if (x < 1 || x >= w - 1) continue;
            final gx = (p[y * w + x + 1] - p[y * w + x - 1]).abs();
            final gy = (p[(y + 1) * w + x] - p[(y - 1) * w + x]).abs();
            if (gx > gy) sum += gx - gy;
          }
        }
        final v = sum / (_cell * _cell);
        score[cy * cols + cx] = v;
        if (v > peak) peak = v;
      }
    }
    if (peak < 30) return null; // nothing with strong parallel bars

    // Grow from the strongest cells through weaker ones, so thin bars at the
    // far end of the code still join the box.
    final strong = peak * 0.35, weak = peak * 0.14;
    final on = List<bool>.generate(cols * rows, (i) => score[i] >= weak);

    // Largest group of neighbouring cells.
    final seen = List<bool>.filled(cols * rows, false);
    var best = <int>[];
    var bestWeight = 0.0;
    for (var i = 0; i < on.length; i++) {
      if (!on[i] || seen[i] || score[i] < strong) continue;
      final group = <int>[];
      final stack = [i];
      seen[i] = true;
      while (stack.isNotEmpty) {
        final c = stack.removeLast();
        group.add(c);
        final cx = c % cols, cy = c ~/ cols;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final nx = cx + dx, ny = cy + dy;
            if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
            final n = ny * cols + nx;
            if (on[n] && !seen[n]) {
              seen[n] = true;
              stack.add(n);
            }
          }
        }
      }
      final weight = group.fold<double>(0, (a, c) => a + score[c]);
      if (weight > bestWeight) {
        bestWeight = weight;
        best = group;
      }
    }

    var minX = cols, minY = rows, maxX = -1, maxY = -1;
    for (final c in best) {
      final cx = c % cols, cy = c ~/ cols;
      if (cx < minX) minX = cx;
      if (cx > maxX) maxX = cx;
      if (cy < minY) minY = cy;
      if (cy > maxY) maxY = cy;
    }
    if (maxX < 0) return null;

    // Trim rows and columns at the edge that are mostly background, so the
    // box hugs the bars and not the text printed around them.
    double rowMean(int cy) {
      var t = 0.0;
      for (var cx = minX; cx <= maxX; cx++) {
        t += score[cy * cols + cx];
      }
      return t / (maxX - minX + 1);
    }

    var rowPeak = 0.0;
    for (var cy = minY; cy <= maxY; cy++) {
      rowPeak = rowPeak > rowMean(cy) ? rowPeak : rowMean(cy);
    }
    while (minY < maxY && rowMean(minY) < rowPeak * 0.3) {
      minY++;
    }
    while (maxY > minY && rowMean(maxY) < rowPeak * 0.3) {
      maxY--;
    }
    double colMean(int cx) {
      var t = 0.0;
      for (var cy = minY; cy <= maxY; cy++) {
        t += score[cy * cols + cx];
      }
      return t / (maxY - minY + 1);
    }

    var colPeak = 0.0;
    for (var cx = minX; cx <= maxX; cx++) {
      colPeak = colPeak > colMean(cx) ? colPeak : colMean(cx);
    }
    while (minX < maxX && colMean(minX) < colPeak * 0.4) {
      minX++;
    }
    while (maxX > minX && colMean(maxX) < colPeak * 0.4) {
      maxX--;
    }
    final bw = maxX - minX + 1, bh = maxY - minY + 1;
    // Barcode-shaped: big enough, mostly filled, wider than a sliver.
    // At least ~12% of the frame wide and ~10% tall: smaller marks are text.
    if (bw < 10 || bh < 8) return null;
    if (best.length < 0.5 * bw * bh) return null;
    if (bw < 0.6 * bh) return null;

    // Parallel bars: vertical edges clearly outweigh horizontal ones inside.
    var sumGx = 0.0, sumGy = 0.0;
    for (var y = math.max(1, minY * _cell); y < math.min(h - 1, (maxY + 1) * _cell); y++) {
      for (var x = math.max(1, minX * _cell); x < math.min(w - 1, (maxX + 1) * _cell); x++) {
        sumGx += (p[y * w + x + 1] - p[y * w + x - 1]).abs();
        sumGy += (p[(y + 1) * w + x] - p[(y - 1) * w + x]).abs();
      }
    }
    if (sumGx < 2.2 * sumGy) return null;

    return Rect.fromLTRB(
      minX * _cell / w,
      minY * _cell / h,
      (maxX + 1) * _cell / w,
      (maxY + 1) * _cell / h,
    );
  }

  /// Bars at any angle: cells where the edges all run one way (the structure
  /// tensor is strongly one-sided) and agree with their neighbours, grown into
  /// the largest block, then a box turned to the bars' direction.
  BarcodeShape? _detectRotated(GrayFrame f) {
    final w = f.width, h = f.height, p = f.luma;
    final cols = w ~/ _cell, rows = h ~/ _cell;
    if (cols < 8 || rows < 8) return null;

    final aniso = Float32List(cols * rows); // amplitude of the one-sided edges
    final energy = Float32List(cols * rows);
    final theta = Float32List(cols * rows); // direction of the edges
    var peak = 0.0;
    for (var cy = 0; cy < rows; cy++) {
      for (var cx = 0; cx < cols; cx++) {
        var jxx = 0.0, jyy = 0.0, jxy = 0.0;
        for (var y = cy * _cell; y < (cy + 1) * _cell; y++) {
          if (y < 1 || y >= h - 1) continue;
          for (var x = cx * _cell; x < (cx + 1) * _cell; x++) {
            if (x < 1 || x >= w - 1) continue;
            final gx = (p[y * w + x + 1] - p[y * w + x - 1]).toDouble();
            final gy = (p[(y + 1) * w + x] - p[(y - 1) * w + x]).toDouble();
            jxx += gx * gx;
            jyy += gy * gy;
            jxy += gx * gy;
          }
        }
        const n = _cell * _cell;
        final d = math.sqrt((jxx - jyy) * (jxx - jyy) + 4 * jxy * jxy);
        final i = cy * cols + cx;
        aniso[i] = math.sqrt(d / n).toDouble();
        energy[i] = (jxx + jyy) / n;
        theta[i] = 0.5 * math.atan2(2 * jxy, jxx - jyy);
        if (aniso[i] > peak) peak = aniso[i];
      }
    }
    if (peak < 30) return null;

    final strong = peak * 0.35, weak = peak * 0.14;
    final on = List<bool>.generate(cols * rows, (i) => aniso[i] >= weak);
    // Neighbours agree on the direction (within about 25 degrees).
    bool agree(int a, int b) => math.cos(2 * (theta[a] - theta[b])) >= 0.64;

    final seen = List<bool>.filled(cols * rows, false);
    var best = <int>[];
    var bestWeight = 0.0;
    for (var i = 0; i < on.length; i++) {
      if (!on[i] || seen[i] || aniso[i] < strong) continue;
      final group = <int>[];
      final stack = [i];
      seen[i] = true;
      while (stack.isNotEmpty) {
        final c = stack.removeLast();
        group.add(c);
        final cx = c % cols, cy = c ~/ cols;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final nx = cx + dx, ny = cy + dy;
            if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
            final nb = ny * cols + nx;
            if (on[nb] && !seen[nb] && agree(c, nb)) {
              seen[nb] = true;
              stack.add(nb);
            }
          }
        }
      }
      final weight = group.fold<double>(0, (a, c) => a + aniso[c]);
      if (weight > bestWeight) {
        bestWeight = weight;
        best = group;
      }
    }
    if (best.length < 30) return null;

    // The bars' normal: the average edge direction (doubled-angle average).
    var sx = 0.0, sy = 0.0, anisoSum = 0.0, energySum = 0.0;
    for (final c in best) {
      sx += aniso[c] * math.cos(2 * theta[c]);
      sy += aniso[c] * math.sin(2 * theta[c]);
      anisoSum += aniso[c] * aniso[c];
      energySum += energy[c];
    }
    final theta0 = 0.5 * math.atan2(sy, sx);
    final ux = math.cos(theta0), uy = math.sin(theta0); // across the bars
    final vx = -uy, vy = ux; // along the bars

    // Strong parallel edges: the group's edges are mostly one-sided.
    if (anisoSum / (energySum == 0 ? 1 : energySum) < 0.35) return null;

    // Extent of the group along and across the bars, in cells, trimmed where
    // a slice is mostly background.
    final us = <int, List<double>>{}, vs = <int, List<double>>{};
    for (final c in best) {
      final px = ((c % cols) + 0.5) * _cell, py = ((c ~/ cols) + 0.5) * _cell;
      final ub = ((px * ux + py * uy) / _cell).floor();
      final vb = ((px * vx + py * vy) / _cell).floor();
      (us[ub] ??= []).add(aniso[c]);
      (vs[vb] ??= []).add(aniso[c]);
    }
    (int, int)? trim(Map<int, List<double>> m, double ratio) {
      final keys = m.keys.toList()..sort();
      double mean(int k) => m[k] == null ? 0 : m[k]!.reduce((a, b) => a + b) / m[k]!.length;
      var peakMean = 0.0;
      for (final k in keys) {
        peakMean = math.max(peakMean, mean(k));
      }
      var lo = keys.first, hi = keys.last;
      while (lo < hi && mean(lo) < peakMean * ratio) {
        lo++;
      }
      while (hi > lo && mean(hi) < peakMean * ratio) {
        hi--;
      }
      return (lo, hi);
    }

    final tu = trim(us, 0.4), tv = trim(vs, 0.3);
    if (tu == null || tv == null) return null;
    final bw = tu.$2 - tu.$1 + 1, bh = tv.$2 - tv.$1 + 1;
    if (bw < 10 || bh < 8) return null;
    if (bw < 0.6 * bh) return null;
    var inside = 0;
    for (final c in best) {
      final px = ((c % cols) + 0.5) * _cell, py = ((c ~/ cols) + 0.5) * _cell;
      final ub = ((px * ux + py * uy) / _cell).floor();
      final vb = ((px * vx + py * vy) / _cell).floor();
      if (ub >= tu.$1 && ub <= tu.$2 && vb >= tv.$1 && vb <= tv.$2) inside++;
    }
    if (inside < 0.4 * bw * bh) return null;

    // Bars are long lines along the code: sampled along the bars the picture
    // hardly changes, across them it changes a lot. Tables and text do not.
    // The direction found from the edges is a few degrees off, which smears
    // thin bars, so it is refined by trying nearby angles on the middle of
    // the box and keeping the one where the bars are cleanest.
    final u0 = tu.$1 * _cell.toDouble(), u1 = (tu.$2 + 1) * _cell.toDouble();
    final v0 = tv.$1 * _cell.toDouble(), v1 = (tv.$2 + 1) * _cell.toDouble();
    final hu = (u1 - u0) / 2, hv = (v1 - v0) / 2;
    final mu = (u0 + u1) / 2, mv = (v0 + v1) / 2;
    final centreX = mu * ux + mv * vx, centreY = mu * uy + mv * vy;

    ({double ratio, int crossings}) bars(double a) {
      final cx = math.cos(a), sy = math.sin(a);
      final ax = cx, ay = sy, bx = -sy, by = cx;
      final profile = <double>[];
      var total = 0.0, totalSq = 0.0, n = 0;
      for (var du = -hu * 0.7; du < hu * 0.7; du += 1) {
        var sum = 0.0, cnt = 0;
        for (var dv = -hv * 0.5; dv < hv * 0.5; dv += 1) {
          final x = (centreX + du * ax + dv * bx).round();
          final y = (centreY + du * ay + dv * by).round();
          if (x < 0 || y < 0 || x >= w || y >= h) continue;
          final val = p[y * w + x].toDouble();
          sum += val;
          cnt++;
          total += val;
          totalSq += val * val;
          n++;
        }
        if (cnt > 0) profile.add(sum / cnt);
      }
      if (n < 100 || profile.length < 10) return (ratio: 0.0, crossings: 0);
      final mean = total / n;
      final varAll = totalSq / n - mean * mean;
      if (varAll <= 1) return (ratio: 0.0, crossings: 0);
      var pm = 0.0;
      for (final v in profile) {
        pm += v;
      }
      pm /= profile.length;
      var pv = 0.0;
      for (final v in profile) {
        pv += (v - pm) * (v - pm);
      }
      // Dark and light stripes: how often the profile crosses its middle
      // (with a margin, so noise does not count).
      var lo = profile.first, hi = profile.first;
      for (final v in profile) {
        lo = math.min(lo, v);
        hi = math.max(hi, v);
      }
      final mid = (lo + hi) / 2, gap = (hi - lo) * 0.2;
      var crossings = 0;
      bool? dark;
      for (final v in profile) {
        if (v < mid - gap) {
          if (dark == false) crossings++;
          dark = true;
        } else if (v > mid + gap) {
          if (dark == true) crossings++;
          dark = false;
        }
      }
      return (ratio: (pv / profile.length) / varAll, crossings: crossings);
    }

    var bestAngle = theta0, best0 = bars(theta0);
    for (var d = -8; d <= 8; d++) {
      final a = theta0 + d * math.pi / 180;
      final r = bars(a);
      if (r.ratio > best0.ratio) {
        best0 = r;
        bestAngle = a;
      }
    }
    // Real bars: clean stripes and plenty of them.
    if (best0.ratio < 0.5 || best0.crossings < 12) return null;

    final rx = math.cos(bestAngle), ry = math.sin(bestAngle);
    final sx2 = -ry, sy2 = rx;
    Offset corner(double du, double dv) => Offset(
      (centreX + du * rx + dv * sx2) / w,
      (centreY + du * ry + dv * sy2) / h,
    );
    final theta1 = bestAngle;
    // Turn so the code reads upright: bars' normal pointing to the right.
    var angle = theta1;
    if (angle > math.pi / 2) angle -= math.pi;
    if (angle <= -math.pi / 2) angle += math.pi;
    return BarcodeShape([
      corner(-hu, -hv),
      corner(hu, -hv),
      corner(hu, hv),
      corner(-hu, hv),
    ], angle: angle);
  }
}
