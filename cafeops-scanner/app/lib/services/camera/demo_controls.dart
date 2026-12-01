import 'package:flutter/foundation.dart';

/// What the simulated camera returns, and switches for edge cases. A dev
/// tool for the local emulator and `?sim=1`, not part of the product.
///
/// The emulator page (`web/emulator.html`) drives these through
/// `lib/dev/emulator_bridge.dart`; the in-app flask sheet edits the same
/// object.
class DemoControls extends ChangeNotifier {
  /// GTIN-14 the fake camera "reads" at step 1. Default: the sample photo's
  /// product with its check digit corrected.
  static const defaultGtin = '00078742351827';
  static const defaultLot = 'B8491';
  static const defaultBestBy = '10/24/2026';

  String _scanGtin = defaultGtin;
  String _lot = defaultLot;
  String _bestBy = defaultBestBy;

  /// Tag the fake camera reads next; empty means a random free tag.
  String _nextTag = '';

  bool _barcodeNotFound = false;
  bool _nextCaptureBlurry = false;
  bool _lowLight = false;
  bool _tagInUse = false;
  bool _ocrFails = false;
  bool _noWifi = false;

  String get scanGtin => _scanGtin;
  String get lot => _lot;
  String get bestBy => _bestBy;
  String get nextTag => _nextTag;
  bool get barcodeNotFound => _barcodeNotFound;
  bool get nextCaptureBlurry => _nextCaptureBlurry;
  bool get lowLight => _lowLight;
  bool get tagInUse => _tagInUse;
  bool get ocrFails => _ocrFails;

  /// No connection: barcode and text recognition fail, so the data is typed.
  bool get noWifi => _noWifi;

  set scanGtin(String v) => _set(() => _scanGtin = v);
  set lot(String v) => _set(() => _lot = v);
  set bestBy(String v) => _set(() => _bestBy = v);
  set nextTag(String v) => _set(() => _nextTag = v);
  set barcodeNotFound(bool v) => _set(() => _barcodeNotFound = v);
  set nextCaptureBlurry(bool v) => _set(() => _nextCaptureBlurry = v);
  set lowLight(bool v) => _set(() => _lowLight = v);
  set tagInUse(bool v) => _set(() => _tagInUse = v);
  set ocrFails(bool v) => _set(() => _ocrFails = v);
  set noWifi(bool v) => _set(() => _noWifi = v);

  /// The barcode as printed: 12-digit UPC-A when the GTIN starts with two
  /// zeros, else 13-digit EAN-13.
  ({String raw, String format}) get printedBarcode {
    final ean13 = _scanGtin.length == 14 ? _scanGtin.substring(1) : _scanGtin;
    return ean13.startsWith('0') && ean13.length == 13
        ? (raw: ean13.substring(1), format: 'upc_a')
        : (raw: ean13, format: 'ean_13');
  }

  /// Blurry applies to one capture only.
  bool takeBlurry() {
    if (!_nextCaptureBlurry) return false;
    _nextCaptureBlurry = false;
    notifyListeners();
    return true;
  }

  Map<String, Object> toMap() => {
        'scanGtin': _scanGtin,
        'lot': _lot,
        'bestBy': _bestBy,
        'nextTag': _nextTag,
        'barcodeNotFound': _barcodeNotFound,
        'nextCaptureBlurry': _nextCaptureBlurry,
        'lowLight': _lowLight,
        'tagInUse': _tagInUse,
        'ocrFails': _ocrFails,
        'noWifi': _noWifi,
      };

  void applyMap(Map<Object?, Object?> m) {
    T pick<T>(String k, T current) => m[k] is T ? m[k] as T : current;
    _scanGtin = pick('scanGtin', _scanGtin);
    _lot = pick('lot', _lot);
    _bestBy = pick('bestBy', _bestBy);
    _nextTag = pick('nextTag', _nextTag);
    _barcodeNotFound = pick('barcodeNotFound', _barcodeNotFound);
    _nextCaptureBlurry = pick('nextCaptureBlurry', _nextCaptureBlurry);
    _lowLight = pick('lowLight', _lowLight);
    _tagInUse = pick('tagInUse', _tagInUse);
    _ocrFails = pick('ocrFails', _ocrFails);
    _noWifi = pick('noWifi', _noWifi);
    notifyListeners();
  }

  void _set(VoidCallback f) {
    f();
    notifyListeners();
  }
}
