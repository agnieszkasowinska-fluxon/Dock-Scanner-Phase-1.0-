import '../camera/camera_service.dart';
import '../camera/demo_controls.dart';
import 'ocr.dart';
import 'ocr_factory_stub.dart' if (dart.library.js_interop) 'ocr_factory_web.dart' as impl;

/// Scripted OCR with the simulated camera, Tesseract.js with the real one.
OcrService createOcrService(CameraService camera, DemoControls demo) =>
    camera.isSimulated ? ScriptedOcr(demo) : impl.createRealOcr();
