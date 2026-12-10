import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tinda_track_v2/db/daos/customer_dao.dart';
import 'package:tinda_track_v2/db/daos/item_dao.dart';
import 'package:tinda_track_v2/db/daos/sales_dao.dart';
import 'package:tinda_track_v2/db/daos/stock_movement_dao.dart';
import 'package:tinda_track_v2/db/database_helper.dart';

void main() {
  late Database db;
  late ItemDao itemDao;
  late SalesDao salesDao;
  late CustomerDao customerDao;
  late StockMovementDao stockDao;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    DatabaseHelper.injectDatabase(db);
    await DatabaseHelper.instance.createSchema(db);

    itemDao = DatabaseHelper.instance.itemDao;
    salesDao = DatabaseHelper.instance.salesDao;
    customerDao = DatabaseHelper.instance.customerDao;
    stockDao = DatabaseHelper.instance.stockMovementDao;
  });

  tearDown(() async {
    await db.close();
  });

  group('ItemDao unit tests', () {
    test('CRUD and barcode lookup through ItemDao', () async {
      final now = DateTime.now().toIso8601String();
      await itemDao.insertItem({
        'id': 'dao-item-1',
        'name': 'Kopiko Lucky Day',
        'category_id': 'cat_drinks',
        'price': 25.0,
        'cost_price': 18.0,
        'quantity': 30,
        'barcode': '1234567890123',
        'low_stock_threshold': 5,
        'updated_at': now,
      });

      final item = await itemDao.getItemById('dao-item-1');
      expect(item, isNotNull);
      expect(item!['name'], equals('Kopiko Lucky Day'));

      final byBarcode = await itemDao.getItemByBarcode('1234567890123');
      expect(byBarcode, isNotNull);
      expect(byBarcode!['id'], equals('dao-item-1'));

      await itemDao.updateItem({
        'id': 'dao-item-1',
        'price': 27.5,
      });
      final updated = await itemDao.getItemById('dao-item-1');
      expect(updated!['price'], equals(27.5));

      final count = await itemDao.getItemsCount(query: 'Lucky Day');
      expect(count, equals(1));

      await itemDao.deleteItem('dao-item-1');
      final deleted = await itemDao.getItemById('dao-item-1');
      expect(deleted, isNull);
    });

    test('getExpiringItems queries future and past expiration dates correctly',
        () async {
      final today = DateTime.now();
      final pastDate = today
          .subtract(const Duration(days: 2))
          .toIso8601String()
          .substring(0, 10);
      final expiringSoon =
          today.add(const Duration(days: 3)).toIso8601String().substring(0, 10);
      final farFuture = today
          .add(const Duration(days: 90))
          .toIso8601String()
          .substring(0, 10);

      await itemDao.insertItem({
        'id': 'exp-0',
        'name': 'Expired Milk',
        'category_id': 'cat_drinks',
        'price': 40.0,
        'quantity': 5,
        'expiration_date': pastDate,
        'updated_at': today.toIso8601String(),
      });
      await itemDao.insertItem({
        'id': 'exp-1',
        'name': 'Bread Loaf',
        'category_id': 'cat_snacks',
        'price': 45.0,
        'quantity': 10,
        'expiration_date': expiringSoon,
        'updated_at': today.toIso8601String(),
      });
      await itemDao.insertItem({
        'id': 'exp-2',
        'name': 'Canned Milk',
        'category_id': 'cat_canned',
        'price': 50.0,
        'quantity': 20,
        'expiration_date': farFuture,
        'updated_at': today.toIso8601String(),
      });

      final expiringItems = await itemDao.getExpiringItems(daysAhead: 7);
      expect(expiringItems.length, equals(2));
      expect(expiringItems.map((e) => e['id']).toSet(), equals({'exp-0', 'exp-1'}));

      final count = await itemDao.getExpiringItemCount(daysAhead: 7);
      expect(count, equals(2));
    });
  });

  group('SalesDao unit tests', () {
    test('processCheckout records lines, decrements stock, and returns txId',
        () async {
      final now = DateTime.now().toIso8601String();
      await itemDao.insertItem({
        'id': 'sale-item-1',
        'name': 'Noodles',
        'category_id': 'cat_essentials',
        'price': 15.0,
        'cost_price': 10.0,
        'quantity': 20,
        'updated_at': now,
      });

      final txId = await salesDao.processCheckout([
        (
          itemMap: {
            'id': 'sale-item-1',
            'quantity': 18,
            'updated_at': now,
          },
          saleMap: {
            'id': 'sale-line-1',
            'item_id': 'sale-item-1',
            'quantity_sold': 2,
            'total_price': 30.0,
            'cost_total': 20.0,
            'sold_at': now,
          },
        ),
      ]);

      expect(txId, isNotEmpty);
      final item = await itemDao.getItemById('sale-item-1');
      expect(item!['quantity'], equals(18));

      final lines = await salesDao.getTransactionLines(txId);
      expect(lines.length, equals(1));
      expect(lines.first['quantity_sold'], equals(2));

      // Void transaction
      final voidedCount = await salesDao.voidTransaction(txId);
      expect(voidedCount, equals(1));

      final restoredItem = await itemDao.getItemById('sale-item-1');
      expect(restoredItem!['quantity'], equals(20));
    });

    test('todays revenue and profit aggregate correctly', () async {
      final now = DateTime.now().toIso8601String();
      await salesDao.processCheckout([
        (
          itemMap: <String, dynamic>{}, // Quick item
          saleMap: {
            'id': 'qi-sale-1',
            'item_id': null,
            'quantity_sold': 1,
            'total_price': 50.0,
            'cost_total': 30.0,
            'sold_at': now,
          },
        ),
      ]);

      final revenue = await salesDao.getTodaysRevenue();
      final profit = await salesDao.getTodaysProfit();
      expect(revenue, greaterThanOrEqualTo(50.0));
      expect(profit, greaterThanOrEqualTo(20.0));
    });

    test('quick_label is stored and displayed in transaction lines', () async {
      final now = DateTime.now().toIso8601String();
      final txId = await salesDao.processCheckout([
        (
          itemMap: <String, dynamic>{},
          saleMap: {
            'id': 'qi-label-sale',
            'item_id': null,
            'quick_label': 'Ice Candy Melon',
            'quantity_sold': 3,
            'total_price': 15.0,
            'cost_total': 0.0,
            'sold_at': now,
          },
        ),
      ]);

      final lines = await salesDao.getTransactionLines(txId);
      expect(lines.length, equals(1));
      expect(lines.first['name'], equals('Ice Candy Melon'));
    });
  });

  group('CustomerDao unit tests', () {
    test('customer CRUD and debt transaction updates', () async {
      await customerDao.insertCustomer({
        'id': 'cust-dao-1',
        'name': 'Aling Marites',
        'phone': '09123456789',
        'total_debt': 0.0,
        'created_at': DateTime.now().toIso8601String(),
      });

      final customers = await customerDao.getAllCustomers();
      expect(customers.any((c) => c['id'] == 'cust-dao-1'), isTrue);

      // Charge utang
      await customerDao.recordDebtTransaction(
        customerId: 'cust-dao-1',
        amount: 150.0,
        type: 'charge',
        note: 'Merienda on credit',
      );

      var logs = await customerDao.getDebtLogsForCustomer('cust-dao-1');
      expect(logs.length, equals(1));
      expect(logs.first['amount'], equals(150.0));

      var updatedCusts = await customerDao.getAllCustomers();
      var c = updatedCusts.firstWhere((x) => x['id'] == 'cust-dao-1');
      expect(c['total_debt'], equals(150.0));

      // Pay utang
      await customerDao.recordDebtTransaction(
        customerId: 'cust-dao-1',
        amount: 100.0,
        type: 'payment',
        note: 'Partial payment',
      );

      updatedCusts = await customerDao.getAllCustomers();
      c = updatedCusts.firstWhere((x) => x['id'] == 'cust-dao-1');
      expect(c['total_debt'], equals(50.0));

      // Deleting is refused while a balance is outstanding...
      expect(
        () => customerDao.deleteCustomer('cust-dao-1'),
        throwsA(isA<StateError>()),
      );

      // ...and once settled, the customer and their history go together.
      await customerDao.recordDebtTransaction(
        customerId: 'cust-dao-1',
        amount: 50.0,
        type: 'payment',
      );
      expect(await customerDao.deleteCustomer('cust-dao-1'), 1);
      final remaining = await customerDao.getAllCustomers();
      expect(remaining.any((x) => x['id'] == 'cust-dao-1'), isFalse);
      expect(await customerDao.getDebtLogsForCustomer('cust-dao-1'), isEmpty);
    });
  });

  group('StockMovementDao unit tests', () {
    test('records movements and handles tingi box unpacking', () async {
      final now = DateTime.now().toIso8601String();
      await itemDao.insertItem({
        'id': 'box-parent',
        'name': 'Instant Noodles Box (48s)',
        'category_id': 'cat_essentials',
        'price': 720.0,
        'quantity': 5,
        'updated_at': now,
      });
      await itemDao.insertItem({
        'id': 'piece-child',
        'name': 'Instant Noodles Pouch',
        'category_id': 'cat_essentials',
        'price': 16.0,
        'quantity': 10,
        'parent_item_id': 'box-parent',
        'pieces_per_unit': 48,
        'updated_at': now,
      });

      await stockDao.unpackTingiBox(
        parentItemId: 'box-parent',
        childItemId: 'piece-child',
        boxCount: 2,
        piecesPerUnit: 48,
        parentName: 'Instant Noodles Box (48s)',
        childName: 'Instant Noodles Pouch',
      );

      final parent = await itemDao.getItemById('box-parent');
      final child = await itemDao.getItemById('piece-child');

      expect(parent!['quantity'], equals(3)); // 5 - 2
      expect(child!['quantity'], equals(106)); // 10 + 96

      final movements =
          await stockDao.getStockMovementsWithDetails(itemId: 'box-parent');
      expect(movements.length, equals(1));
      expect(movements.first['qty_change'], equals(-2));
      expect(movements.first['reason'], contains('Tingi Unpack'));
    });
  });
}
