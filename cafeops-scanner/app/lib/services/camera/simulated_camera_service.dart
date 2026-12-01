import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../quality/quality_analyzer.dart';
import 'camera_service.dart';
import 'demo_controls.dart';

/// Stands in for the camera on desktop or when there's no camera: shows the
/// design's sample photos, feeds the same quality analysis as the real
/// camera and returns scripted codes.
class SimulatedCameraService implements CameraService {
  SimulatedCameraService(this.demo, {this.bundle});

  final DemoControls demo;
  final AssetBundle? bundle;

  /// The seeded CafeOps tag, for demoing the in-use safeguard.
  static const inUseTag = 'QR-104118';

  final _status = ValueNotifier(CameraStatus.idle);
  final _frames = StreamController<GrayFrame>.broadcast();
  final _codes = StreamController<DetectedCode>.broadcast();
  final _scene = ValueNotifier(CameraScene.barcode);
  final _settled = ValueNotifier(false);
  final _rand = Random();
  final _cache = <CameraScene, GrayFrame>{};

  CodeMode _mode = CodeMode.none;
  Timer? _timer;
  DateTime _since = DateTime.now();
  String? _tagForScene;

  static const settleAfter = Duration(milliseconds: 1300);

  @override
  bool get isSimulated => true;

  @override
  ValueListenable<CameraStatus> get status => _status;

  @override
  Stream<GrayFrame> get frames => _frames.stream;

  @override
  Stream<DetectedCode> get codes => _codes.stream;

  @override
  void configure({required CameraScene scene, CodeMode codes = CodeMode.none}) {
    bool invoice(CameraScene s) => s == CameraScene.invoice1 || s == CameraScene.invoice2;
    // Moving between invoice pages keeps the camera steady, like a person
    // holding the phone over the stack; everything else is re-aimed.
    final keepSteady = invoice(scene) && invoice(_scene.value) && _status.value == CameraStatus.ready;
    _scene.value = scene;
    _mode = codes;
    _tagForScene = null;
    if (!keepSteady) {
      _since = DateTime.now();
      _settled.value = false;
    }
  }

  @override
  Future<void> start() async {
    _status.value = CameraStatus.ready;
    _since = DateTime.now();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _status.value = CameraStatus.idle;
  }

  Future<GrayFrame> _frameFor(CameraScene scene) async {
    final cached = _cache[scene];
    if (cached != null) return cached;
    final data = await (bundle ?? rootBundle).load(scene.asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 320);
    final image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final frame = GrayFrame.fromRgba(image.width, image.height, rgba!.buffer.asUint8List());
    image.dispose();
    return _cache[scene] = frame;
  }

  Future<void> _tick() async {
    final scene = _scene.value;
    var frame = await _frameFor(scene);
    final invoice = scene == CameraScene.invoice1 || scene == CameraScene.invoice2;
    final settled = DateTime.now().difference(_since) >= (invoice ? settleAfter * 2 : settleAfter);
    if (_settled.value != settled) _settled.value = settled;
    if (!settled) {
      // Hand shake while "aiming".
      frame = frame.shifted(_rand.nextInt(9) - 4, _rand.nextInt(9) - 4);
    }
    if (demo.lowLight) frame = frame.dimmed(0.22);
    if (!_frames.isClosed) _frames.add(frame);

    if (!settled || _codes.isClosed) return;
    if (_mode == CodeMode.product && scene == CameraScene.barcode && !demo.barcodeNotFound) {
      // The product chosen in the demo controls (default: the sample photo's
      // product, whose printed check digit is corrected).
      final printed = demo.printedBarcode;
      _codes.add(DetectedCode(printed.raw, printed.format));
    } else if (_mode == CodeMode.qr && scene == CameraScene.qrTag) {
      _tagForScene ??= demo.tagInUse
          ? inUseTag
          : demo.nextTag.isNotEmpty
              ? demo.nextTag
              // The sample tag photo prints "QR-104"; never the seeded in-use tag.
              : 'QR-104${(119 + _rand.nextInt(880)).toString().padLeft(3, '0')}';
      _codes.add(DetectedCode(_tagForScene!, 'qr_code'));
    }
  }

  @override
  Widget buildPreview(BuildContext context) => _SimPreview(
        scene: _scene,
        settled: _settled,
        demo: demo,
      );

  @override
  Future<CapturedPhoto> capture() async {
    final scene = _scene.value;
    final data = await (bundle ?? rootBundle).load(scene.asset);
    var frame = await _frameFor(scene);
    if (demo.takeBlurry()) frame = frame.blurred(4);
    if (demo.lowLight) frame = frame.dimmed(0.22);
    return CapturedPhoto(
      jpeg: data.buffer.asUint8List(),
      width: 1600,
      height: 1600,
      frame: frame,
    );
  }

  @override
  bool get torchSupported => true;

  @override
  Future<void> setTorch(bool on) async {
    // Turning the "torch" on clears simulated low light.
    if (on && demo.lowLight) demo.lowLight = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _frames.close();
    _codes.close();
  }
}

class _SimPreview extends StatelessWidget {
  const _SimPreview({required this.scene, required this.settled, required this.demo});

  final ValueListenable<CameraScene> scene;
  final ValueListenable<bool> settled;
  final DemoControls demo;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([scene, settled, demo]),
      builder: (context, _) {
        final dim = demo.lowLight;
        return ClipRect(
          child: AnimatedScale(
            scale: settled.value ? 1.04 : 1.14,
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            child: AnimatedRotation(
              turns: settled.value ? 0 : -0.006,
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                  dim ? const Color(0xC8000000) : const Color(0x00000000),
                  BlendMode.srcATop,
                ),
                child: Image.asset(
                  scene.value.asset,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
