import 'package:flutter/foundation.dart';

import '../camera/camera_service.dart';
import '../camera/demo_controls.dart';

/// What step 2 reads from the lot and date stamp (R-C.3).
@immutable
class LotDateReading {
  const LotDateReading({this.lot, this.bestBy, this.text = ''});

  final String? lot;

  /// Normalized to MM/DD/YYYY.
  final String? bestBy;
  final String text;

  static const empty = LotDateReading();
}

abstract class OcrService {
  /// Starts loading the OCR engine early, so the first read is faster.
  void warmUp() {}

  Future<LotDateReading> readLotAndDate(CapturedPhoto photo);
}

/// Scripted results for the simulated camera: the lot and best-by set in the
/// demo controls (default: the values on the design's sample photo).
class ScriptedOcr implements OcrService {
  ScriptedOcr(this.demo);
  final DemoControls demo;

  @override
  void warmUp() {}

  @override
  Future<LotDateReading> readLotAndDate(CapturedPhoto photo) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (demo.ocrFails) return LotDateReading.empty;
    return LotDateReading(lot: demo.lot, bestBy: demo.bestBy, text: 'LOT ${demo.lot} BEST BY ${demo.bestBy}');
  }
}

/// No OCR available: step 2 opens empty, "Couldn't read · enter manually".
class NoOcr implements OcrService {
  @override
  void warmUp() {}

  @override
  Future<LotDateReading> readLotAndDate(CapturedPhoto photo) async => LotDateReading.empty;
}

const _months = {
  'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4, 'MAY': 5, 'JUN': 6,
  'JUL': 7, 'AUG': 8, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12,
};

String _two(int n) => n.toString().padLeft(2, '0');

String? _mdy(int m, int d, int y) {
  if (y < 100) y += 2000;
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final days = DateTime(y, m + 1, 0).day;
  if (d > days) return null;
  return '${_two(m)}/${_two(d)}/$y';
}

/// Picks a lot number and a date out of OCR text from a date stamp.
///
/// Dates: MM/DD/YYYY, MM/DD/YY, MM-DD-YYYY, DD MMM YYYY, MMM DD YYYY.
/// Lot: the token after LOT / L: / BATCH, else the first mixed
/// letter-and-digit token that isn't part of the date.
LotDateReading parseLotAndDate(String raw) {
  final text = raw.toUpperCase().replaceAll(RegExp(r'[|]'), ' ');

  String? date;
  String? dateSource;
  // Prefer a date labelled BEST BY / EXP / USE BY; never take a packing or
  // production date.
  RegExpMatch? numeric;
  var numericScore = -1;
  for (final m in RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b').allMatches(text)) {
    final lineStart = text.lastIndexOf('\n', m.start) + 1;
    final label = text.substring(lineStart, m.start);
    if (RegExp(r'PACK|PKG|PK\b|MFG|PROD|MADE').hasMatch(label)) continue;
    final score = RegExp(r'BEST|\bBB\b|EXP|USE').hasMatch(label) ? 1 : 0;
    if (score > numericScore) {
      numeric = m;
      numericScore = score;
    }
  }
  if (numeric != null) {
    date = _mdy(int.parse(numeric[1]!), int.parse(numeric[2]!), int.parse(numeric[3]!));
    dateSource = numeric[0];
  }
  if (date == null) {
    final dMy = RegExp(r'\b(\d{1,2})\s*([A-Z]{3})[A-Z]*\.?\s*(\d{2,4})\b').firstMatch(text);
    final mDy = RegExp(r'\b([A-Z]{3})[A-Z]*\.?\s*(\d{1,2}),?\s*(\d{4})\b').firstMatch(text);
    if (dMy != null && _months.containsKey(dMy[2])) {
      date = _mdy(_months[dMy[2]]!, int.parse(dMy[1]!), int.parse(dMy[3]!));
      dateSource = dMy[0];
    } else if (mDy != null && _months.containsKey(mDy[1])) {
      date = _mdy(_months[mDy[1]]!, int.parse(mDy[2]!), int.parse(mDy[3]!));
      dateSource = mDy[0];
    }
  }

  String? lot;
  final labeled = RegExp(r'\b(?:LOT|L|BATCH)\s*(?:NO\.?|#)?\s*[:.#]?\s*([A-Z0-9][A-Z0-9\-]{2,15})\b')
      .firstMatch(text);
  if (labeled != null) {
    lot = labeled[1];
  } else {
    final rest = dateSource == null ? text : text.replaceFirst(dateSource, ' ');
    final candidates = RegExp(r'\b[A-Z0-9\-]{4,15}\b').allMatches(rest).map((m) => m[0]!);
    for (final c in candidates) {
      final hasDigit = c.contains(RegExp(r'\d'));
      final hasLetter = c.contains(RegExp(r'[A-Z]'));
      if (hasDigit && hasLetter && !_months.keys.any(c.startsWith)) {
        lot = c;
        break;
      }
    }
  }
  if (lot != null && lot == dateSource) lot = null;
  return LotDateReading(lot: lot, bestBy: date, text: raw);
}
