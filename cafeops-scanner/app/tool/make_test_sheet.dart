// Writes web/test-sheet.html: real barcodes for every product in the
// fixtures plus a few QR tags, to scan with a phone (open it on a laptop
// screen or print it). Run from app/: `dart run tool/make_test_sheet.dart`.
import 'dart:convert';
import 'dart:io';

import 'package:barcode/barcode.dart';

void main() {
  final products = (jsonDecode(File('assets/fixtures/products.json').readAsStringSync()) as Map)['products'] as List;
  final cards = StringBuffer();

  for (final p in products.cast<Map>()) {
    final gtin14 = p['gtin'] as String;
    final ean13 = gtin14.substring(1); // drop the GTIN-14 indicator digit
    final upcA = ean13.startsWith('0');
    final code = upcA ? Barcode.upcA() : Barcode.ean13();
    final data = upcA ? ean13.substring(1) : ean13;
    final svg = code.toSvg(data, width: 260, height: 110, fontHeight: 16);
    cards.writeln('<figure>$svg<figcaption>${_esc(p['name'] as String)}<br><code>$gtin14</code> '
        '(${upcA ? 'UPC-A' : 'EAN-13'})</figcaption></figure>');
  }

  // Free tags, plus the seeded in-use tag to try the safeguard.
  for (final tag in ['QR-104201', 'QR-104202', 'QR-104203', 'QR-104118']) {
    final svg = Barcode.qrCode().toSvg(tag, width: 150, height: 150);
    final note = tag == 'QR-104118' ? ' (already in use)' : '';
    cards.writeln('<figure>$svg<figcaption><code>$tag</code>$note</figcaption></figure>');
  }

  File('web/test-sheet.html').writeAsStringSync('''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Dock Scanner test sheet</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 24px; background: #fff; color: #111; }
  h1 { font-size: 20px; } p { color: #444; max-width: 60ch; }
  main { display: grid; grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); gap: 24px; }
  figure { margin: 0; padding: 12px; border: 1px solid #ddd; border-radius: 12px; text-align: center; }
  figcaption { font-size: 13px; margin-top: 8px; } svg { max-width: 100%; height: auto; }
</style></head><body>
<h1>Dock Scanner test sheet</h1>
<p>Barcodes for every product in the prototype's product list, and QR tags. Scan them with the app's camera
(step 1 for barcodes, Tag Assignment for QR tags). Real products that aren't in this list show
"No product with this barcode".</p>
<main>
$cards</main>
</body></html>
''');
  stdout.writeln('Wrote web/test-sheet.html (${products.length} barcodes, 4 tags)');
}

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;');
