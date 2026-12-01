import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dock_scanner/services/quality/quality_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

Future<GrayFrame> _load(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync(), targetWidth: 320);
  final img = (await codec.getNextFrame()).image;
  final rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return GrayFrame.fromRgba(img.width, img.height, rgba!.buffer.asUint8List());
}

void main() {
  const analyzer = QualityAnalyzer();
  const policy = QualityPolicy();
  final assets = Directory('assets/sim').listSync().whereType<File>().map((f) => f.path).toList()..sort();

  testWidgets('sample photos are sharp, blurred copies are not', (tester) async {
    await tester.runAsync(() async {
      for (final path in assets) {
        final f = await _load(path);
        final sharp = analyzer.analyze(f);
        final blurred = analyzer.analyze(f.blurred(4));
        final dark = analyzer.analyze(f.dimmed(0.22));
        // ignore: avoid_print
        print('${path.split('/').last.padRight(18)} $sharp\n${' ' * 18} blurred: $blurred\n${' ' * 18} dark: ${dark.brightness.toStringAsFixed(0)}');
        expect(policy.isSharp(sharp), isTrue, reason: path);
        expect(policy.isSharp(blurred), isFalse, reason: path);
        expect(policy.isLowLight(dark), isTrue, reason: path);
        expect(policy.isLowLight(sharp), isFalse, reason: path);
      }
    });
  });

  test('motion between shifted frames', () {
    final f = GrayFrame(4, 4, Uint8List.fromList(List.generate(16, (i) => i * 16)));
    expect(analyzer.analyze(f, previous: f).motion, 0);
    expect(analyzer.analyze(f.shifted(1, 0), previous: f).motion, greaterThan(0));
  });
}
