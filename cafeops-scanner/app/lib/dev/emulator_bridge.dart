import '../app/build_info.dart';
import '../services/camera/demo_controls.dart';
import 'emulator_bridge_stub.dart'
    if (dart.library.js_interop) 'emulator_bridge_web.dart'
    as impl;

/// Connects the app to the emulator page (`web/emulator.html`) when it runs
/// inside it: the page sets the demo controls and jumps to screens, and gets
/// back which screen is showing. Returns the function that reports the screen.
/// Outside the emulator it does nothing.
void Function(String) startEmulatorBridge(
  DemoControls demo,
  void Function(String target) onJump,
) => impl.startEmulatorBridge(demo, buildLabel, onJump);
