import 'dart:js_interop';

import 'package:web/web.dart' as web;

void watchForUpdates(void Function() onReady) {
  // Service workers need https (or localhost).
  if (!web.window.isSecureContext) return;
  final sw = web.window.navigator.serviceWorker;
  // The first install also changes the controller; only a replacement is an
  // update.
  var hadController = sw.controller != null;
  sw.addEventListener(
    'controllerchange',
    ((web.Event _) {
      if (hadController) onReady();
      hadController = true;
    }).toJS,
  );
  // An installed app can stay open for days: look for a new version each
  // time it comes back to the foreground.
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) {
      if (web.document.visibilityState != 'visible') return;
      sw.getRegistration().toDart.then((reg) => reg?.update()).ignore();
    }).toJS,
  );
}

void reloadApp() => web.window.location.reload();
