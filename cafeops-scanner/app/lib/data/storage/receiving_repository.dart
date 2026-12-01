import 'dart:math';
import 'dart:typed_data';

import 'package:idb_shim/idb.dart';

import '../../domain/models.dart';

/// Everything the core loop stores on the device, in IndexedDB (spec 04 §4).
/// Nothing is sent anywhere in the prototype build (R-X.13).
class ReceivingRepository {
  ReceivingRepository._(this._db);

  static const _dbName = 'dock_scanner';
  static const _version = 1;

  static const _meta = 'meta';
  static const _batches = 'batches';
  static const _items = 'items';
  static const _photos = 'photos';
  static const _drafts = 'drafts';

  final Database _db;
  final _rand = Random();

  static Future<ReceivingRepository> open(IdbFactory factory) async {
    final db = await factory.open(
      _dbName,
      version: _version,
      onUpgradeNeeded: (e) {
        final db = e.database;
        if (e.oldVersion < 1) {
          db.createObjectStore(_meta);
          db.createObjectStore(_batches, keyPath: 'id');
          final items = db.createObjectStore(_items, keyPath: 'id');
          // A tag identifies exactly one item (R-T.16).
          items.createIndex('qrTag', 'qrTag', unique: true);
          items.createIndex('gtinLot', 'gtinLot');
          items.createIndex('batchId', 'batchId');
          db.createObjectStore(_photos, keyPath: 'id');
          db.createObjectStore(_drafts);
        }
      },
    );
    return ReceivingRepository._(db);
  }

  void close() => _db.close();

  String _newId(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_rand.nextInt(1 << 20).toRadixString(36)}';

  // ---- meta ------------------------------------------------------------

  Future<Object?> _getMeta(String key) async {
    final txn = _db.transaction(_meta, idbModeReadOnly);
    final value = await txn.objectStore(_meta).getObject(key);
    await txn.completed;
    return value;
  }

  Future<void> _putMeta(String key, Object value) async {
    final txn = _db.transaction(_meta, idbModeReadWrite);
    await txn.objectStore(_meta).put(value, key);
    await txn.completed;
  }

  /// Grid overlay is remembered across sessions; flash isn't (spec 02 §6).
  Future<bool> gridEnabled() async => (await _getMeta('grid')) == true;
  Future<void> setGridEnabled(bool on) => _putMeta('grid', on);

  /// Batch ids `B-0001`, `B-0002`, … [inferred].
  Future<String> _nextBatchId() async {
    final txn = _db.transaction(_meta, idbModeReadWrite);
    final store = txn.objectStore(_meta);
    final n = ((await store.getObject('batchSeq')) as int? ?? 0) + 1;
    await store.put(n, 'batchSeq');
    await txn.completed;
    return 'B-${n.toString().padLeft(4, '0')}';
  }

  // ---- photos ----------------------------------------------------------

  Future<String> savePhoto(Uint8List jpeg, {required int width, required int height}) async {
    final id = _newId('p');
    final txn = _db.transaction(_photos, idbModeReadWrite);
    await txn.objectStore(_photos).put({
      'id': id,
      'jpeg': jpeg,
      'w': width,
      'h': height,
    });
    await txn.completed;
    return id;
  }

  Future<StoredPhoto?> getPhoto(String id) async {
    final txn = _db.transaction(_photos, idbModeReadOnly);
    final m = await txn.objectStore(_photos).getObject(id) as Map?;
    await txn.completed;
    if (m == null) return null;
    return StoredPhoto(
      id: id,
      jpeg: _bytes(m['jpeg']),
      width: m['w'] as int,
      height: m['h'] as int,
    );
  }

  Future<void> deletePhotos(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    final txn = _db.transaction(_photos, idbModeReadWrite);
    final store = txn.objectStore(_photos);
    for (final id in ids) {
      await store.delete(id);
    }
    await txn.completed;
  }

  static Uint8List _bytes(Object? v) {
    if (v is Uint8List) return v;
    if (v is List<int>) return Uint8List.fromList(v);
    throw StateError('Unexpected photo data: ${v.runtimeType}');
  }

  // ---- batches ---------------------------------------------------------

  Future<Batch> createBatch({
    required String? vendor,
    required String? po,
    required DateTime deliveryDate,
    required List<String> invoicePhotoIds,
    bool detailsSkipped = false,
  }) async {
    final batch = Batch(
      id: await _nextBatchId(),
      vendor: vendor,
      po: po,
      deliveryDate: deliveryDate,
      invoicePhotoIds: invoicePhotoIds,
      createdAt: DateTime.now(),
      detailsSkipped: detailsSkipped,
    );
    final txn = _db.transaction(_batches, idbModeReadWrite);
    await txn.objectStore(_batches).put(batch.toMap());
    await txn.completed;
    return batch;
  }

  Future<Batch?> getBatch(String id) async {
    final txn = _db.transaction(_batches, idbModeReadOnly);
    final m = await txn.objectStore(_batches).getObject(id) as Map?;
    await txn.completed;
    return m == null ? null : Batch.fromMap(m);
  }

  Future<List<String>> vendorHistory() async {
    final txn = _db.transaction(_batches, idbModeReadOnly);
    final all = await txn.objectStore(_batches).getAll();
    await txn.completed;
    return {
      for (final m in all)
        if ((m as Map)['vendor'] != null) m['vendor'] as String,
    }.toList();
  }

  // ---- items -----------------------------------------------------------

  /// Saves a finished item (R-T.10) in one transaction. Throws
  /// [TagInUseException] if the tag already belongs to another item.
  Future<Item> commitItem({
    required InProgressItem draft,
    required String qrTag,
    required String? vendor,
  }) async {
    final item = Item(
      id: _newId('i'),
      batchId: draft.batchId,
      name: draft.name ?? '',
      gtin: draft.gtin ?? '—',
      lot: draft.lot ?? '',
      bestBy: draft.bestBy ?? '',
      noLot: draft.noLot,
      noBestBy: draft.noBestBy,
      noneSteps: draft.noneSteps,
      photoIds: draft.photoIds,
      extraPhotos: draft.extraPhotos,
      photosReused: draft.photosReused,
      qrTag: qrTag,
      scannedAt: DateTime.now(),
      vendor: vendor,
    );
    final txn = _db.transactionList([_items, _drafts], idbModeReadWrite);
    final items = txn.objectStore(_items);
    final existing = await items.index('qrTag').get(qrTag);
    if (existing != null) {
      txn.abort();
      await txn.completed.catchError((_) => txn.database);
      throw TagInUseException(qrTag, Item.fromMap(existing as Map));
    }
    await items.put(item.toMap());
    await txn.objectStore(_drafts).delete('current');
    await txn.completed;
    return item;
  }

  /// Forgets every saved item and its photos, so the QR tag numbers used in
  /// earlier sessions can be used again (R-T.24). Called when a new receiving
  /// starts. Batches and the unfinished draft are kept.
  Future<void> clearSavedItems() async {
    final txn = _db.transaction(_items, idbModeReadWrite);
    final store = txn.objectStore(_items);
    final all = await store.getAll();
    await store.clear();
    await txn.completed;
    final photos = <String>{};
    for (final m in all) {
      final item = Item.fromMap(m as Map);
      for (final id in item.photoIds) {
        if (id != null && !id.startsWith('asset:')) photos.add(id);
      }
      for (final list in item.extraPhotos.values) {
        for (final id in list) {
          if (!id.startsWith('asset:')) photos.add(id);
        }
      }
    }
    await deletePhotos(photos);
  }

  Future<Item?> itemByTag(String qrTag) async {
    final txn = _db.transaction(_items, idbModeReadOnly);
    final m = await txn.objectStore(_items).index('qrTag').get(qrTag);
    await txn.completed;
    return m == null ? null : Item.fromMap(m as Map);
  }

  /// Most recent saved item with the same GTIN and lot (R-C.16).
  Future<Item?> itemByGtinLot(String gtin, String lot) async {
    final txn = _db.transaction(_items, idbModeReadOnly);
    final all = await txn.objectStore(_items).index('gtinLot').getAll('$gtin|$lot');
    await txn.completed;
    if (all.isEmpty) return null;
    final items = all.map((m) => Item.fromMap(m as Map)).toList()
      ..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    return items.first;
  }

  /// Most recent saved item of [batchId] with the same GTIN, whatever its lot
  /// (R-C.16). Items of other receivings do not count.
  Future<Item?> itemByGtin(String gtin, {required String batchId}) async {
    final txn = _db.transaction(_items, idbModeReadOnly);
    final all = await txn.objectStore(_items).getAll();
    await txn.completed;
    final items = [
      for (final m in all)
        if ((m as Map)['gtin'] == gtin && m['batchId'] == batchId) Item.fromMap(m),
    ]..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    return items.isEmpty ? null : items.first;
  }

  Future<int> itemCount(String batchId) async {
    final txn = _db.transaction(_items, idbModeReadOnly);
    final n = await txn.objectStore(_items).index('batchId').count(batchId);
    await txn.completed;
    return n;
  }

  // ---- draft -----------------------------------------------------------

  Future<void> saveDraft(InProgressItem draft) async {
    final txn = _db.transaction(_drafts, idbModeReadWrite);
    await txn.objectStore(_drafts).put(draft.toMap(), 'current');
    await txn.completed;
  }

  Future<InProgressItem?> loadDraft() async {
    final txn = _db.transaction(_drafts, idbModeReadOnly);
    final m = await txn.objectStore(_drafts).getObject('current') as Map?;
    await txn.completed;
    return m == null ? null : InProgressItem.fromMap(m);
  }

  /// Discards the draft and the photos it owns. Reused photos belong to
  /// the matched item and are kept.
  Future<void> discardDraft(InProgressItem draft) async {
    await deletePhotos(draft.ownPhotoIds);
    final txn = _db.transaction(_drafts, idbModeReadWrite);
    await txn.objectStore(_drafts).delete('current');
    await txn.completed;
  }
}

class TagInUseException implements Exception {
  TagInUseException(this.tag, this.linkedItem);
  final String tag;
  final Item linkedItem;

  @override
  String toString() => '$tag is already in use';
}
