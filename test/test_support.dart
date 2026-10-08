import 'package:tinda_track_v2/models/item.dart';

/// Builds a canonical [Item] for tests, overriding select fields.
Item makeItem({
  String id = 'test-item-1',
  String name = 'Bear Brand Swak 33g',
  String categoryId = 'cat_drinks',
  double price = 15.0,
  int quantity = 45,
  String? barcode = '4800361397003',
  int lowStockThreshold = 5,
}) {
  return Item(
    id: id,
    name: name,
    categoryId: categoryId,
    price: price,
    quantity: quantity,
    barcode: barcode,
    updatedAt: '2026-08-26T00:00:00.000',
    lowStockThreshold: lowStockThreshold,
  );
}
