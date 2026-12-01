import 'dart:js_interop';

import 'package:idb_shim/idb_browser.dart';
import 'package:web/web.dart' as web;

IdbFactory createIdbFactory() => idbFactoryBrowser;

void requestPersistentStorage() {
  try {
    web.window.navigator.storage.persist().toDart.ignore();
  } catch (_) {
    // Not supported; the data still persists, it can just be evicted.
  }
}
