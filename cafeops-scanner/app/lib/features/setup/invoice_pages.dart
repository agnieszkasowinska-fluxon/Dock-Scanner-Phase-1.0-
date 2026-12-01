import 'package:flutter/foundation.dart';

/// A photographed invoice page, kept in memory for thumbnails and stored on
/// the device as soon as it's kept.
@immutable
class InvoicePage {
  const InvoicePage({required this.photoId, required this.jpeg});
  final String photoId;
  final Uint8List jpeg;
}

/// The pages of the invoice being photographed (spec 01 §3.1, §4).
class InvoicePages extends ValueNotifier<List<InvoicePage>> {
  InvoicePages() : super(const []);

  int get count => value.length;

  void add(InvoicePage page) => value = [...value, page];

  /// Replaces page [n] (1-based) and returns the replaced page.
  InvoicePage replace(int n, InvoicePage page) {
    final old = value[n - 1];
    value = [...value]..[n - 1] = page;
    return old;
  }

  /// Removes page [n] (1-based); the rest renumber.
  InvoicePage removeAt(int n) {
    final old = value[n - 1];
    value = [...value]..removeAt(n - 1);
    return old;
  }

  void clear() => value = const [];
}
