import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Finds barcodes and QR codes in the live video.
///
/// Uses the browser's built-in `BarcodeDetector` when it supports the
/// formats we need (Chrome on Android). Otherwise — iPhone Safari, Firefox,
/// desktop browsers without it — it loads the self-hosted `barcode-detector`
/// ponyfill (zxing-wasm) from `web/vendor/barcode-detector/`, so it also
/// works offline. `?barcode=zxing` forces the fallback for testing.
class BarcodeEngine {
  BarcodeEngine._(this._constructor, this.name);

  final JSFunction _constructor;

  /// `native` or `zxing`, for diagnostics.
  final String name;

  static const productFormats = ['ean_13', 'ean_8', 'upc_a', 'upc_e', 'itf'];
  static const qrFormats = ['qr_code'];
  static const _base = 'vendor/barcode-detector';

  static Future<BarcodeEngine>? _loading;

  /// Loads once; later calls share the same engine.
  static Future<BarcodeEngine> load() => _loading ??= _load();

  static Future<BarcodeEngine> _load() async {
    final forceFallback = Uri.base.queryParameters['barcode'] == 'zxing';
    if (!forceFallback && await _nativeSupports([...productFormats, ...qrFormats])) {
      return BarcodeEngine._(globalContext.getProperty<JSFunction>('BarcodeDetector'.toJS), 'native');
    }
    await _loadScript('$_base/ponyfill.js');
    final api = globalContext.getProperty<JSObject>('BarcodeDetectionAPI'.toJS);
    final wasmUrl = Uri.base.resolve('$_base/zxing_reader.wasm').toString();
    api.callMethod<JSAny?>(
      'prepareZXingModule'.toJS,
      {
        'overrides': {
          'locateFile': ((JSString path, JSString prefix) =>
                  path.toDart.endsWith('.wasm') ? wasmUrl.toJS : '${prefix.toDart}${path.toDart}'.toJS)
              .toJS,
        },
        // Start fetching and compiling the wasm right away.
        'fireImmediately': true,
      }.jsify(),
    );
    return BarcodeEngine._(api.getProperty<JSFunction>('BarcodeDetector'.toJS), 'zxing');
  }

  /// Whether the built-in reader exists and handles all [formats]. Some
  /// browsers expose `BarcodeDetector` but support no formats.
  static Future<bool> _nativeSupports(List<String> formats) async {
    if (!globalContext.has('BarcodeDetector')) return false;
    try {
      final ctor = globalContext.getProperty<JSObject>('BarcodeDetector'.toJS);
      final supported = await ctor
          .callMethod<JSPromise<JSArray<JSString>>>('getSupportedFormats'.toJS)
          .toDart;
      final have = supported.toDart.map((s) => s.toDart).toSet();
      return formats.every(have.contains);
    } catch (_) {
      return false;
    }
  }

  static Future<void> _loadScript(String src) async {
    final done = Completer<void>();
    final script = web.document.createElement('script') as web.HTMLScriptElement
      ..src = src
      ..async = true;
    script.onload = ((web.Event _) => done.complete()).toJS;
    script.onerror = ((web.Event _) => done.completeError('Could not load $src')).toJS;
    web.document.head!.append(script);
    await done.future;
  }

  /// A detector for [formats].
  BarcodeDetectorJS create(List<String> formats) =>
      BarcodeDetectorJS._(_constructor.callAsConstructor<JSObject>({'formats': formats}.jsify()));
}

extension type BarcodeDetectorJS._(JSObject _) implements JSObject {
  external JSPromise<JSArray<DetectedBarcodeJS>> detect(JSObject image);
}

extension type DetectedBarcodeJS._(JSObject _) implements JSObject {
  external String get rawValue;
  external String get format;
  external web.DOMRectReadOnly get boundingBox;
}
