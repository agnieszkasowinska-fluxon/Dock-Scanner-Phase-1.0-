import 'dart:convert';

import 'package:flutter/services.dart';

import '../../domain/models.dart';

/// Reference data shipped with the app as JSON fixtures.
///
/// In the real app these come from CafeOps: the product database (every
/// scanned product exists there, R-C.30), the ingredient catalog (works
/// offline, R-C.33) and history used for duplicate detection (R-C.17).
class ReferenceData {
  ReferenceData({
    required this.products,
    required this.catalog,
    required this.vendors,
    required this.history,
  });

  final Map<String, Product> products;
  final List<CatalogEntry> catalog;
  final List<String> vendors;

  /// Seeded "CafeOps" items, for demoing duplicate match and the tag-in-use
  /// safeguard [inferred].
  final List<Item> history;

  static Future<ReferenceData> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    Future<Map> json(String name) async =>
        jsonDecode(await b.loadString('assets/fixtures/$name')) as Map;

    final products = await json('products.json');
    final catalog = await json('catalog.json');
    final vendors = await json('vendors.json');
    final history = await json('history.json');

    return ReferenceData(
      products: {
        for (final p in products['products'] as List)
          (p as Map)['gtin'] as String: Product(
            gtin: p['gtin'] as String,
            name: p['name'] as String,
          ),
      },
      catalog: [
        for (final c in catalog['catalog'] as List)
          CatalogEntry(
            name: (c as Map)['name'] as String,
            category: c['category'] as String,
            icon: c['icon'] as String,
          ),
      ],
      vendors: List<String>.from(vendors['vendors'] as List),
      history: [
        for (final h in history['items'] as List)
          Item(
            id: (h as Map)['id'] as String,
            batchId: h['batchId'] as String,
            name: h['name'] as String,
            gtin: h['gtin'] as String,
            lot: h['lot'] as String,
            bestBy: h['bestBy'] as String,
            photoIds: List<String?>.from(h['photoIds'] as List),
            qrTag: h['qrTag'] as String,
            scannedAt: DateTime.parse(h['scannedAt'] as String),
            vendor: h['vendor'] as String?,
            status: 'synced',
          ),
      ],
    );
  }

  Product? productByGtin(String gtin14) => products[gtin14];

  Item? historyByGtinLot(String gtin, String lot) {
    for (final i in history) {
      if (i.gtin == gtin && i.lot == lot) return i;
    }
    return null;
  }

  Item? historyByTag(String tag) {
    for (final i in history) {
      if (i.qrTag == tag) return i;
    }
    return null;
  }
}
