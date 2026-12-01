import 'dart:convert';
import 'dart:io';

import 'package:dock_scanner/core/util/dates.dart';
import 'package:dock_scanner/core/util/gs1.dart';
import 'package:dock_scanner/core/util/qr_tag.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GS1 (R-C.37, R-C.42)', () {
    test('real barcodes pass the check digit', () {
      for (final g in ['036000291452', '4006381333931', '96385074', '00041383090172']) {
        expect(hasValidCheckDigit(g), isTrue, reason: g);
      }
    });

    test("the design's made-up sample GTINs fail", () {
      expect(hasValidCheckDigit('00078742351829'), isFalse);
      expect(hasValidCheckDigit('00070852993013'), isFalse);
    });

    test('every fixture GTIN is valid and 14 digits', () {
      final json = jsonDecode(File('assets/fixtures/products.json').readAsStringSync()) as Map;
      for (final p in json['products'] as List) {
        final g = (p as Map)['gtin'] as String;
        expect(g.length, 14, reason: g);
        expect(hasValidCheckDigit(g), isTrue, reason: g);
      }
    });

    test('manual input checks run in order', () {
      expect(checkGtinInput(''), GtinCheck.empty);
      expect(checkGtinInput('12345'), GtinCheck.badLength);
      expect(checkGtinInput('036000291453'), GtinCheck.badCheckDigit);
      expect(checkGtinInput('036000291452'), GtinCheck.ok);
    });

    test('pads to 14 digits', () {
      expect(padGtin14('036000291452'), '00036000291452');
    });

    test('UPC-E expands to UPC-A', () {
      expect(expandUpcE('04252614'), '042100005264');
      expect(normalizeScannedGtin('04252614', format: 'upc_e'), '00042100005264');
    });

    test('scanned values are normalized or rejected', () {
      expect(normalizeScannedGtin('4006381333931', format: 'ean_13'), '04006381333931');
      expect(normalizeScannedGtin('4006381333932', format: 'ean_13'), isNull);
      expect(normalizeScannedGtin('ABC'), isNull);
    });
  });

  group('Delivery date window (R-S.20, R-S.17)', () {
    test('one month back, same day', () {
      expect(earliestDeliveryDate(DateTime(2026, 10, 23)), DateTime(2026, 9, 23));
    });
    test('clamps to the shorter month', () {
      expect(earliestDeliveryDate(DateTime(2026, 3, 31)), DateTime(2026, 2, 28));
      expect(earliestDeliveryDate(DateTime(2028, 3, 31)), DateTime(2028, 2, 29));
    });
    test('January goes back to December of the previous year', () {
      expect(earliestDeliveryDate(DateTime(2027, 1, 15)), DateTime(2026, 12, 15));
    });
    test('allowed range is inclusive, future excluded', () {
      final today = DateTime(2026, 10, 23, 15, 30);
      expect(isDeliveryDateAllowed(DateTime(2026, 9, 23), today), isTrue);
      expect(isDeliveryDateAllowed(DateTime(2026, 9, 22), today), isFalse);
      expect(isDeliveryDateAllowed(DateTime(2026, 10, 23), today), isTrue);
      expect(isDeliveryDateAllowed(DateTime(2026, 10, 24), today), isFalse);
    });
    test('help text', () {
      final today = DateTime(2026, 10, 23);
      expect(deliveryDateHelp(today, today), 'Today');
      expect(deliveryDateHelp(DateTime(2026, 10, 20), today), 'Past delivery');
    });
  });

  group('Best-by parser (R-C.7)', () {
    test('accepts real dates only', () {
      expect(parseBestBy('10/24/2026'), DateTime(2026, 10, 24));
      expect(parseBestBy('02/29/2028'), DateTime(2028, 2, 29));
      expect(parseBestBy('02/29/2026'), isNull);
      expect(parseBestBy('02/30/2026'), isNull);
      expect(parseBestBy('13/01/2026'), isNull);
      expect(parseBestBy('1/2/2026'), isNull);
      expect(parseBestBy(''), isNull);
    });
  });

  group('QR tags (R-T.2, R-T.4)', () {
    test('payloads', () {
      expect(parseTagPayload('QR-104118'), 'QR-104118');
      expect(parseTagPayload('qr-104118'), 'QR-104118');
      expect(parseTagPayload('104118'), 'QR-104118');
      expect(parseTagPayload('https://example.com'), isNull);
      expect(tagIdFromDigits('7'), 'QR-7');
    });
  });
}
