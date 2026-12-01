import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../services/camera/demo_controls.dart';

/// Returns a function that tells the emulator page which screen is showing,
/// so its jump buttons can highlight it.
void Function(String) startEmulatorBridge(
  DemoControls demo,
  String build,
  void Function(String target) onJump,
) {
  final parent = web.window.parent;
  if (parent == null || parent.strictEquals(web.window).toDart) return (_) {}; // not in a frame
  final origin = web.window.location.origin;

  void post(String type) => parent.postMessage(
        {'source': 'dock-app', 'type': type, 'values': demo.toMap(), 'build': build}.jsify(),
        origin.toJS,
      );

  web.window.addEventListener(
    'message',
    ((web.MessageEvent e) {
      if (e.origin != origin) return;
      final data = e.data.dartify();
      if (data is! Map || data['source'] != 'dock-emulator') return;
      switch (data['type']) {
        case 'set':
          if (data['values'] is Map) demo.applyMap(data['values'] as Map);
        case 'get':
          post('state');
        case 'jump':
          if (data['target'] is String) onJump(data['target'] as String);
      }
    }).toJS,
  );
  demo.addListener(() => post('state'));
  post('ready');
  return (target) => parent.postMessage(
        {'source': 'dock-app', 'type': 'nav', 'target': target}.jsify(),
        origin.toJS,
      );
}
