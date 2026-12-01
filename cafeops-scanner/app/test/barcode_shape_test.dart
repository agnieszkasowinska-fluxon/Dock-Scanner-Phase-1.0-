import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dock_scanner/services/quality/quality_analyzer.dart';
import 'package:dock_scanner/services/recognition/barcode_shape.dart';
import 'package:flutter_test/flutter_test.dart';

Future<GrayFrame> _frame(String path) async {
  final bytes = File(path).readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 320);
  final image = (await codec.getNextFrame()).image;
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return GrayFrame.fromRgba(image.width, image.height, rgba!.buffer.asUint8List());
}

void main() {
  const detector = BarcodeShapeDetector();

  testWidgets('finds the barcode on the sample label photo', (tester) async {
    await tester.runAsync(() async {
      final fr = await _frame('assets/sim/1-barcode.jpg');
      final r = detector.detect(fr)?.bounds;
      expect(r, isNotNull);
      // The printed bars span roughly x 0.29-0.78 and y 0.33-0.60 of the photo.
      expect(r!.left, inInclusiveRange(0.25, 0.35));
      expect(r.right, inInclusiveRange(0.68, 0.8));
      expect(r.top, inInclusiveRange(0.3, 0.42));
      expect(r.bottom, inInclusiveRange(0.55, 0.66));
    });
  });

  testWidgets('keeps finding the whole barcode when the hand shakes', (tester) async {
    await tester.runAsync(() async {
      final base = await _frame('assets/sim/1-barcode.jpg');
      for (final (dx, dy) in [(-4, -4), (4, 4), (-4, 4), (4, -4), (0, 3)]) {
        final r = detector.detect(base.shifted(dx, dy))?.bounds;
        expect(r, isNotNull, reason: 'shift $dx,$dy');
        expect(r!.right, greaterThan(0.68), reason: 'shift $dx,$dy: $r');
        expect(r.left, lessThan(0.36), reason: 'shift $dx,$dy: $r');
      }
    });
  });

  testWidgets('finds nothing on the other sample photos', (tester) async {
    await tester.runAsync(() async {
      for (final name in ['2-lot-exp', '3-package', '4-ingredients', '5-nutrition', 'qr-tag']) {
        final r = detector.detect(await _frame('assets/sim/$name.jpg'));
        expect(r, isNull, reason: '$name $r');
      }
    });
  });

  /// A synthetic barcode on a light label, turned by [degrees] about the middle
  /// of a 320 x 240 frame.
  GrayFrame barcodeAt(double degrees, {double scale = 1.0, int cx = 160, int cy = 120}) {
    const w = 320, h = 240;
    final a = degrees * math.pi / 180;
    final ca = math.cos(a), sa = math.sin(a);
    final luma = Uint8List(w * h)..fillRange(0, w * h, 150);
    // Bar widths (px) in a pattern with thick and thin bars.
    const pattern = [2, 1, 3, 1, 2, 2, 1, 3, 2, 1, 1, 2, 3, 1, 2, 1, 1, 3, 2, 2, 1, 2, 3, 1, 1, 2, 2, 1, 3, 1, 2, 1, 1, 2, 3, 1, 2, 2, 1, 1];
    final edges = <double>[0];
    for (final p in pattern.take(30)) {
      edges.add(edges.last + p * 2.0 * scale);
    }
    final bw = edges.last, bh = 70.0 * scale;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        // To the barcode's own axes.
        final dx = x - cx, dy = y - cy;
        final u = dx * ca + dy * sa + bw / 2, v = -dx * sa + dy * ca + bh / 2;
        if (u < -6 || u > bw + 6 || v < -6 || v > bh + 6) continue;
        luma[y * w + x] = 235; // the label
        if (u < 0 || u > bw || v < 0 || v > bh) continue;
        // Which bar?
        var k = 0;
        while (k < edges.length - 1 && edges[k + 1] <= u) {
          k++;
        }
        luma[y * w + x] = k.isEven ? 25 : 235;
      }
    }
    return GrayFrame(w, h, luma);
  }

  test('finds a barcode that is turned, with the box turned to match', () {
    for (final deg in [0.0, 20.0, 35.0, -30.0, 90.0, 60.0]) {
      final s = detector.detect(barcodeAt(deg));
      expect(s, isNotNull, reason: 'turned $deg degrees');
      final b = s!.bounds;
      expect((b.center.dx - 0.5).abs(), lessThan(0.08), reason: 'centre x at $deg: $s');
      expect((b.center.dy - 0.5).abs(), lessThan(0.08), reason: 'centre y at $deg: $s');
    }
    final tilted = detector.detect(barcodeAt(30))!;
    final c = tilted.corners;
    // Its top edge is not level: the box is turned.
    expect((c[1].dy - c[0].dy).abs(), greaterThan(0.05));
  });

  test('a barcode is still found small, and an empty or noisy frame has none', () {
    expect(detector.detect(barcodeAt(25, scale: 0.7)), isNotNull);
    expect(detector.detect(GrayFrame(320, 240, Uint8List(320 * 240)..fillRange(0, 320 * 240, 120))), isNull);
    final rnd = math.Random(3);
    expect(
      detector.detect(GrayFrame(320, 240, Uint8List.fromList(List.generate(320 * 240, (_) => rnd.nextInt(256))))),
      isNull,
      reason: 'noise has no parallel bars',
    );
  });

  /// [f] turned by [degrees] about its middle (nearest pixel, grey fill).
  GrayFrame turned(GrayFrame f, double degrees) {
    final a = degrees * math.pi / 180;
    final ca = math.cos(a), sa = math.sin(a);
    final out = Uint8List(f.width * f.height)..fillRange(0, f.width * f.height, 120);
    final cx = f.width / 2, cy = f.height / 2;
    for (var y = 0; y < f.height; y++) {
      for (var x = 0; x < f.width; x++) {
        final dx = x - cx, dy = y - cy;
        final sx = (cx + dx * ca + dy * sa).round(), sy = (cy - dx * sa + dy * ca).round();
        if (sx < 0 || sy < 0 || sx >= f.width || sy >= f.height) continue;
        out[y * f.width + x] = f.luma[sy * f.width + sx];
      }
    }
    return GrayFrame(f.width, f.height, out);
  }

  testWidgets('finds the real sample barcode when it is turned, and the box turns with it', (tester) async {
    await tester.runAsync(() async {
      final base = await _frame('assets/sim/1-barcode.jpg');
      for (final deg in [20.0, -25.0, 40.0]) {
        final s = detector.detect(turned(base, deg));
        expect(s, isNotNull, reason: 'turned $deg');
        // The box is turned the same way (the sign follows the picture's y axis).
        expect(s!.angle.abs() * 180 / math.pi, inInclusiveRange(deg.abs() - 12, deg.abs() + 12), reason: 'angle at $deg: $s');
        expect(s.bounds.center.dx, inInclusiveRange(0.3, 0.7), reason: 'near the middle at $deg: $s');
      }
    });
  });
}
