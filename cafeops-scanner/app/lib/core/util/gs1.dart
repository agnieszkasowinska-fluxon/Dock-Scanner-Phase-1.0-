/// GS1 barcode number rules (spec: R-C.37, R-C.42).
library;

const gtinLengths = {8, 12, 13, 14};

/// The GS1 check digit for [body] (all digits except the check digit).
///
/// Starting from the rightmost digit of [body], digits are weighted 3, 1, 3…
int computeCheckDigit(String body) {
  var sum = 0;
  for (var i = 0; i < body.length; i++) {
    final digit = body.codeUnitAt(body.length - 1 - i) - 48;
    sum += digit * (i.isEven ? 3 : 1);
  }
  return (10 - sum % 10) % 10;
}

bool isDigits(String s) => s.isNotEmpty && RegExp(r'^\d+$').hasMatch(s);

bool hasValidCheckDigit(String gtin) {
  if (!isDigits(gtin) || gtin.length < 2) return false;
  final body = gtin.substring(0, gtin.length - 1);
  return computeCheckDigit(body) == gtin.codeUnitAt(gtin.length - 1) - 48;
}

/// Pads a GTIN to 14 digits with leading zeros (R-C.42).
String padGtin14(String gtin) => gtin.padLeft(14, '0');

/// Expands an 8-digit UPC-E code to its 12-digit UPC-A form.
/// Returns null when [upce] isn't a valid UPC-E number.
String? expandUpcE(String upce) {
  if (upce.length != 8 || !isDigits(upce)) return null;
  final ns = upce[0];
  if (ns != '0' && ns != '1') return null;
  final d = upce.substring(1, 7);
  final check = upce[7];
  final String manufacturerProduct;
  switch (d[5]) {
    case '0':
    case '1':
    case '2':
      manufacturerProduct = '${d[0]}${d[1]}${d[5]}0000${d[2]}${d[3]}${d[4]}';
    case '3':
      manufacturerProduct = '${d[0]}${d[1]}${d[2]}00000${d[3]}${d[4]}';
    case '4':
      manufacturerProduct = '${d[0]}${d[1]}${d[2]}${d[3]}00000${d[4]}';
    default:
      manufacturerProduct = '${d[0]}${d[1]}${d[2]}${d[3]}${d[4]}0000${d[5]}';
  }
  final upca = '$ns$manufacturerProduct$check';
  return hasValidCheckDigit(upca) ? upca : null;
}

/// Outcome of the length and check-digit tests in the manual barcode loop
/// (spec 02 §7.1, checks 1–3).
enum GtinCheck { empty, badLength, badCheckDigit, ok }

GtinCheck checkGtinInput(String input) {
  if (input.isEmpty) return GtinCheck.empty;
  if (!isDigits(input) || !gtinLengths.contains(input.length)) {
    return GtinCheck.badLength;
  }
  if (!hasValidCheckDigit(input)) return GtinCheck.badCheckDigit;
  return GtinCheck.ok;
}

/// Normalizes a barcode value read by the camera to a padded GTIN-14, or
/// returns null when it isn't a valid GTIN.
String? normalizeScannedGtin(String raw, {String? format}) {
  final digits = raw.trim();
  if (!isDigits(digits)) return null;
  if (format == 'upc_e' || (digits.length == 8 && format == null && digits.startsWith('0'))) {
    final upca = expandUpcE(digits);
    if (upca != null) return padGtin14(upca);
    if (format == 'upc_e') return null;
  }
  if (!gtinLengths.contains(digits.length)) return null;
  if (!hasValidCheckDigit(digits)) return null;
  return padGtin14(digits);
}
