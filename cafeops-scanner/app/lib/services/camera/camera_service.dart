import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../quality/quality_analyzer.dart';

/// What the camera is pointed at. The real camera ignores it; the simulated
/// camera picks the matching sample photo and scripted results.
enum CameraScene {
  barcode('assets/sim/1-barcode.jpg'),
  lotExp('assets/sim/2-lot-exp.jpg'),
  package('assets/sim/3-package.jpg'),
  ingredients('assets/sim/4-ingredients.jpg'),
  nutrition('assets/sim/5-nutrition.jpg'),
  invoice1('assets/sim/invoice-p1.jpg'),
  invoice2('assets/sim/invoice-p2.jpg'),
  qrTag('assets/sim/qr-tag.jpg');

  const CameraScene(this.asset);
  final String asset;

  static CameraScene forStep(int step) => switch (step) {
        1 => barcode,
        2 => lotExp,
        3 => package,
        4 => ingredients,
        _ => nutrition,
      };
}

/// Which codes to look for while the camera runs.
enum CodeMode { none, product, qr }

enum CameraStatus { idle, starting, ready, denied, unavailable }

@immutable
class DetectedCode {
  const DetectedCode(this.raw, this.format);
  final String raw;

  /// BarcodeDetector format name, e.g. `ean_13`, `upc_a`, `qr_code`.
  final String format;
}

@immutable
class CapturedPhoto {
  const CapturedPhoto({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.frame,
  });

  final Uint8List jpeg;
  final int width;
  final int height;

  /// Small grayscale version for the quality check.
  final GrayFrame frame;
}

/// The camera, behind one interface so the flows don't care whether it is
/// the phone's real camera or the simulated one (spec 04, prototype build).
abstract class CameraService {
  bool get isSimulated;

  ValueListenable<CameraStatus> get status;

  /// Small grayscale frames, about 5 per second, for live guidance.
  Stream<GrayFrame> get frames;

  /// Barcodes or QR codes found in the live view.
  Stream<DetectedCode> get codes;

  /// Points the camera at a scene and chooses which codes to read.
  void configure({required CameraScene scene, CodeMode codes = CodeMode.none});

  Future<void> start();
  Future<void> stop();

  /// The live preview, filling its box.
  Widget buildPreview(BuildContext context);

  Future<CapturedPhoto> capture();

  bool get torchSupported;
  Future<void> setTorch(bool on);

  void dispose();
}
