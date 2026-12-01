import 'camera_service.dart';
import 'camera_factory_stub.dart'
    if (dart.library.js_interop) 'camera_factory_web.dart' as impl;
import 'demo_controls.dart';
import 'simulated_camera_service.dart';

/// Local dev builds (`tool/dev.sh`) always simulate the camera.
const _forceSim = bool.fromEnvironment('DOCK_SIM');

/// Picks the real camera on a device that has one, the simulated camera
/// otherwise. `?sim=1` forces simulation; `?camera=real` forces the camera.
CameraService createCameraService(DemoControls demo) {
  if (_forceSim) return SimulatedCameraService(demo);
  final mode = impl.cameraModeFromUrl();
  if (mode != 'sim' && (mode == 'real' || impl.realCameraLikely())) {
    final real = impl.createRealCamera();
    if (real != null) return real;
  }
  return SimulatedCameraService(demo);
}
