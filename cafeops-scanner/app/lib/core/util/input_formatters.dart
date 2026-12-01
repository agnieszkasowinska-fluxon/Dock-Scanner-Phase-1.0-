import 'package:flutter/services.dart';

/// PO number: letters, digits and `-`, letters uppercased as typed (R-S.29).
final poInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
  const UpperCaseFormatter(),
];

/// Digits only (manual barcode, manual tag number).
final digitsOnlyFormatter = FilteringTextInputFormatter.digitsOnly;

/// Lot numbers are uppercased as typed (R-C.4).
class UpperCaseFormatter extends TextInputFormatter {
  const UpperCaseFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Best-by input: digits, with slashes inserted as MM/DD/YYYY.
class MdyDateFormatter extends TextInputFormatter {
  const MdyDateFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 8 ? digits.substring(0, 8) : digits;
    final b = StringBuffer();
    for (var i = 0; i < clipped.length; i++) {
      if (i == 2 || i == 4) b.write('/');
      b.write(clipped[i]);
    }
    final text = b.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
