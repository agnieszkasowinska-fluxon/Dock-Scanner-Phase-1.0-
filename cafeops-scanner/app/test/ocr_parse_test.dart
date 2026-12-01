import 'package:dock_scanner/services/recognition/ocr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('labeled lot and numeric date', () {
    final r = parseLotAndDate('LOT B8491\nBEST BY 10/24/2026');
    expect(r.lot, 'B8491');
    expect(r.bestBy, '10/24/2026');
  });
  test('two-digit year and dashes', () {
    final r = parseLotAndDate('L: WM3310  EXP 10-20-26');
    expect(r.lot, 'WM3310');
    expect(r.bestBy, '10/20/2026');
  });
  test('day month-name year', () {
    final r = parseLotAndDate('24 OCT 2026  AR5520');
    expect(r.bestBy, '10/24/2026');
    expect(r.lot, 'AR5520');
  });
  test('month-name day year', () {
    expect(parseLotAndDate('BEST BEFORE JAN 15, 2027').bestBy, '01/15/2027');
  });
  test('impossible dates are ignored', () {
    expect(parseLotAndDate('02/30/2026').bestBy, isNull);
  });
  test('nothing readable', () {
    final r = parseLotAndDate('~~ ..');
    expect(r.lot, isNull);
    expect(r.bestBy, isNull);
  });
  test('prefers the best-by date and skips the packing date', () {
    final r = parseLotAndDate('LOT B8491\nPKG 10/03/2026 14:22\nBEST BY 10/24/2026');
    expect(r.bestBy, '10/24/2026');
    expect(parseLotAndDate('PKG 10/03/2026').bestBy, isNull);
  });
}
