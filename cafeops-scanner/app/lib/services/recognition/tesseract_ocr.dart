import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../camera/camera_service.dart';
import 'ocr.dart';

/// In-browser OCR with Tesseract.js, self-hosted under `web/vendor/tesseract`
/// so it works offline after first use. Loaded only when step 2 needs it.
class TesseractOcr implements OcrService {
  static const _base = 'vendor/tesseract';
  static const minConfidence = 55.0;

  Future<_TesseractWorker>? _worker;

  @override
  void warmUp() {
    _worker ??= _createWorker();
  }

  Future<void> _loadScript() async {
    if (globalContext.has('Tesseract')) return;
    final done = Completer<void>();
    final script = web.document.createElement('script') as web.HTMLScriptElement
      ..src = '$_base/tesseract.min.js'
      ..async = true;
    script.onload = ((web.Event _) => done.complete()).toJS;
    script.onerror = ((web.Event _) => done.completeError('Tesseract failed to load')).toJS;
    web.document.head!.append(script);
    await done.future;
  }

  Future<_TesseractWorker> _createWorker() async {
    await _loadScript();
    final tesseract = globalContext.getProperty<JSObject>('Tesseract'.toJS);
    final options = {
      'workerPath': '$_base/worker.min.js',
      'corePath': '$_base/core',
      'langPath': '$_base/lang',
      'gzip': true,
      'workerBlobURL': false,
    }.jsify();
    final promise = tesseract.callMethod<JSPromise<_TesseractWorker>>(
      'createWorker'.toJS,
      'eng'.toJS,
      1.toJS, // OEM.LSTM_ONLY
      options,
    );
    return promise.toDart;
  }

  @override
  Future<LotDateReading> readLotAndDate(CapturedPhoto photo) async {
    try {
      _worker ??= _createWorker();
      final worker = await _worker!;
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(photo.jpeg)}';
      final result = await worker.recognize(dataUrl.toJS).toDart;
      final data = result.data;
      final text = data.text;
      if (data.confidence < minConfidence) return LotDateReading(text: text);
      return parseLotAndDate(text);
    } catch (_) {
      return LotDateReading.empty;
    }
  }
}

extension type _TesseractWorker._(JSObject _) implements JSObject {
  external JSPromise<_RecognizeResult> recognize(JSAny image);
}

extension type _RecognizeResult._(JSObject _) implements JSObject {
  external _RecognizeData get data;
}

extension type _RecognizeData._(JSObject _) implements JSObject {
  external String get text;
  external double get confidence;
}
