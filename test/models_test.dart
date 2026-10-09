import 'package:flutter_test/flutter_test.dart';
import 'package:tinda_track_v2/models/cart_item.dart';
import 'package:tinda_track_v2/models/category.dart';
import 'package:tinda_track_v2/models/item.dart';
import 'package:tinda_track_v2/models/seasonal_recommendation.dart';

import 'test_support.dart';

void main() {
  group('Item', () {
    test('round-trips through toMap/fromMap', () {
      final item = makeItem();
      final restored = Item.fromMap(item.toMap());

      expect(restored.id, item.id);
      expect(restored.name, item.name);
      expect(restored.categoryId, item.categoryId);
      expect(restored.price, item.price);
      expect(restored.quantity, item.quantity);
      expect(restored.barcode, item.barcode);
      expect(restored.lowStockThreshold, item.lowStockThreshold);
      expect(restored.updatedAt, item.updatedAt);
    });

    test('tolerates null barcode and coerces numeric types', () {
      final row = <String, dynamic>{
        'id': 'i1',
        'name': 'Chicharon',
        'category_id': 'cat_snacks',
        'price': 25, // int in DB
        'quantity': 10.0, // double in DB
        'barcode': null,
        'low_stock_threshold': null,
      };
      final item = Item.fromMap(row);

      expect(item.price, 25.0);
      expect(item.quantity, 10);
      expect(item.barcode, isNull);
      expect(item.lowStockThreshold, 5);
    });

    test('flags low stock and out of stock', () {
      expect(makeItem(quantity: 6).isLowStock, isFalse);
      expect(makeItem(quantity: 5).isLowStock, isTrue);
      expect(makeItem(quantity: 0).isOutOfStock, isTrue);
    });

    test('empty barcode string is stored as null', () {
      final map = makeItem().copyWith(barcode: '').toMap();
      expect(map['barcode'], isNull);
    });

    test('copyWith clears nullable fields', () {
      final withBarcode = makeItem();
      final cleared = withBarcode.copyWith(barcode: null);
      expect(cleared.barcode, isNull);

      final kept = withBarcode.copyWith(quantity: 9);
      expect(kept.barcode, '4800361397003');
      expect(kept.quantity, 9);
    });

    test('isExpired and isExpiringSoon identify past and upcoming dates', () {
      final now = DateTime.now();
      final pastDate = now.subtract(const Duration(days: 2)).toIso8601String().substring(0, 10);
      final soonDate = now.add(const Duration(days: 3)).toIso8601String().substring(0, 10);
      final futureDate = now.add(const Duration(days: 30)).toIso8601String().substring(0, 10);

      final expiredItem = makeItem().copyWith(expirationDate: pastDate);
      final soonItem = makeItem().copyWith(expirationDate: soonDate);
      final futureItem = makeItem().copyWith(expirationDate: futureDate);
      final noExpiryItem = makeItem().copyWith(expirationDate: null);

      expect(expiredItem.isExpired, isTrue);
      expect(expiredItem.isExpiringSoon(), isTrue);

      expect(soonItem.isExpired, isFalse);
      expect(soonItem.isExpiringSoon(), isTrue);

      expect(futureItem.isExpired, isFalse);
      expect(futureItem.isExpiringSoon(), isFalse);

      expect(noExpiryItem.isExpired, isFalse);
      expect(noExpiryItem.isExpiringSoon(), isFalse);
    });
  });

  group('CartItem', () {
    test('rejects additions beyond stock', () {
      final line = CartItem(item: makeItem(quantity: 3));
      expect(line.quantity, 1);
      expect(line.canAdd(3), isFalse); // 1 + 3 > 3
      expect(line.canAdd(2), isTrue);
      line.addOne();
      line.addOne();
      expect(line.canAdd(1), isFalse);
      expect(line.totalPrice, 3 * 15.0);
    });
  });

  group('Category', () {
    test('maps from db row', () {
      final category = Category.fromMap({'id': 'c1', 'name': 'Snacks'});
      expect(category.id, 'c1');
      expect(category.name, 'Snacks');
    });
  });

  group('SeasonalRecommendation', () {
    test('maps from db row with defaults', () {
      final rec = SeasonalRecommendation.fromMap({
        'id': 'r1',
        'event_name': 'Christmas Peak',
      });
      expect(rec.month, 1);
      expect(rec.eventName, 'Christmas Peak');
      expect(rec.urgency, 1);
      expect(rec.weeksBefore, 0);
    });
  });
}
