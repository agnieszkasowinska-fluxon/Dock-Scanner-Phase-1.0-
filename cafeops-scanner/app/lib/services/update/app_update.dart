import 'app_update_stub.dart' if (dart.library.js_interop) 'app_update_web.dart' as impl;

/// Calls [onReady] when a newer version of the installed app has taken over
/// (the service worker was replaced), so the screen can offer a reload.
void watchForUpdates(void Function() onReady) => impl.watchForUpdates(onReady);

/// Reloads the page into the newest version.
void reloadApp() => impl.reloadApp();
