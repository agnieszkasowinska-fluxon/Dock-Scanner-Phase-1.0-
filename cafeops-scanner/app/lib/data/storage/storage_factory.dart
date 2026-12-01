import 'package:idb_shim/idb.dart';

import 'storage_factory_stub.dart' if (dart.library.js_interop) 'storage_factory_web.dart' as impl;

/// IndexedDB in the browser, in-memory elsewhere (tests).
IdbFactory createIdbFactory() => impl.createIdbFactory();

/// Asks the browser not to evict the app's data under storage pressure.
void requestPersistentStorage() => impl.requestPersistentStorage();
