import 'dart:async';

import 'package:flutter/foundation.dart';

import '../camera/camera_service.dart';
import '../recognition/barcode_shape.dart';
import 'quality_analyzer.dart';

/// Turns the camera's live frames into a steady stream of measurements for
/// guidance (ready, low light, glare, page found…).
class LiveAnalysis extends ChangeNotifier {
  LiveAnalysis(this.camera, this.analyzer, this.policy) {
    _sub = camera.frames.listen(_onFrame);
  }

  final CameraService camera;
  final QualityAnalyzer analyzer;
  final QualityPolicy policy;

  static const _shape = BarcodeShapeDetector();

  late final StreamSubscription<GrayFrame> _sub;
  GrayFrame? _previous;

  FrameMetrics? metrics;

  /// Step 1: look for a barcode by shape in every frame.
  bool detectBarcode = false;

  /// The barcode found by shape, as fractions of the last frame; may be rotated.
  BarcodeShape? barcodeShape;

  /// How the barcode found looks, measured on the barcode itself (R-C.119).
  double barcodeSharpness = 0;
  double barcodeBrightness = 0;

  /// Width / height of the frames, for placing [barcodeShape] on screen.
  double frameAspect = 1;

  /// Consecutive steady frames (about 5 per second).
  int steadyFrames = 0;

  bool get lowLight => metrics != null && policy.isLowLight(metrics!);
  bool get glare => metrics != null && policy.hasGlare(metrics!);
  bool get hasText => metrics != null && policy.hasText(metrics!);
  bool get cutOff => metrics != null && policy.isCutOff(metrics!);

  /// The barcode found is in focus.
  bool get barcodeSharp => barcodeShape != null && barcodeSharpness >= policy.minSharpness;

  /// The barcode found is well lit: not dark and no glare over the picture.
  bool get barcodeLit =>
      barcodeShape != null && barcodeBrightness >= policy.lowLightBrightness && !glare;

  /// Held steady for about 0.6 s.
  bool get steady => steadyFrames >= 3;

  void _onFrame(GrayFrame f) {
    final m = analyzer.analyze(f, previous: _previous);
    _previous = f;
    metrics = m;
    frameAspect = f.width / f.height;
    barcodeShape = detectBarcode ? _shape.detect(f) : null;
    if (barcodeShape != null) {
      final r = analyzer.regionStats(f, barcodeShape!.bounds);
      barcodeSharpness = r.sharpness;
      barcodeBrightness = r.brightness;
    }
    steadyFrames = policy.isSteady(m) ? steadyFrames + 1 : 0;
    notifyListeners();
  }

  /// Forget history after the camera is re-aimed (new step or scene).
  void reset() {
    _previous = null;
    steadyFrames = 0;
    metrics = null;
    barcodeShape = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
