import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tinda_track_v2/db/database_helper.dart';
import 'package:tinda_track_v2/providers/cart_provider.dart';
import 'package:tinda_track_v2/repositories/item_repository.dart';
import 'package:tinda_track_v2/repositories/sales_repository.dart';

import 'test_support.dart';

void main() {
  late Database db;
  late ItemRepository itemRepo;
  late SalesRepository salesRepo;
  late CartProvider cart;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    // Fresh in-memory DB per test, injected into the singleton helper.
    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    DatabaseHelper.injectDatabase(db);
    itemRepo = ItemRepository(DatabaseHelper.instance);
    salesRepo = SalesRepository(DatabaseHelper.instance);
    cart = CartProvider(salesRepo);

    // Full unseeded schema matching production.
    await db.execute(
      'CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
    );
    await db.execute('''
      CREATE TABLE items (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category_id TEXT NOT NULL,
        price REAL NOT NULL,
        cost_price REAL DEFAULT 0.0,
        quantity INTEGER NOT NULL,
        barcode TEXT,
        image_path TEXT,
        low_stock_threshold INTEGER DEFAULT 5,
        updated_at TEXT NOT NULL,
        expiration_date TEXT,
        parent_item_id TEXT,
        pieces_per_unit INTEGER DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE sales (
        id TEXT PRIMARY KEY,
        item_id TEXT,
        quick_label TEXT,
        quantity_sold INTEGER NOT NULL,
        total_price REAL NOT NULL,
        cost_total REAL DEFAULT 0.0,
        discount_amount REAL DEFAULT 0.0,
        sold_at TEXT NOT NULL,
        transaction_id TEXT,
        voided INTEGER DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_sales_transaction ON sales (transaction_id)',
    );
    await db.execute('''
      CREATE TABLE seasonal_recommendations (
        id TEXT PRIMARY KEY,
        month INTEGER NOT NULL,
        event_name TEXT NOT NULL,
        product_name TEXT NOT NULL,
        category TEXT NOT NULL,
        reason TEXT NOT NULL,
        urgency INTEGER NOT NULL,
        weeks_before INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS customers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        total_debt REAL DEFAULT 0.0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS debt_logs (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        transaction_id TEXT,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        date TEXT NOT NULL,
        note TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers (id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_movements (
        id TEXT PRIMARY KEY,
        item_id TEXT NOT NULL,
        qty_change INTEGER NOT NULL,
        cost_per_unit REAL DEFAULT 0.0,
        supplier_name TEXT,
        date TEXT NOT NULL,
        reason TEXT NOT NULL,
        FOREIGN KEY (item_id) REFERENCES items (id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await itemRepo.insertItem(makeItem());
    await itemRepo.insertItem(
      makeItem(
        id: 'test-item-2',
        name: 'Kopiko Blanca',
        quantity: 3,
        barcode: null,
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('ItemRepository', () {
    test('CRUD and barcode lookup', () async {
      final items = await itemRepo.getAllItems();
      expect(items.length, 2);
      expect(items.first.name, startsWith('Bear'));

      final found = await itemRepo.getItemByBarcode('4800361397003');
      expect(found, isNotNull);
      expect(found!.id, 'test-item-1');

      expect(await itemRepo.getItemByBarcode('nope'), isNull);

      await itemRepo.updateItem(
        makeItem(quantity: 99).copyWith(updatedAt: '2026-08-26T01:00:00.000'),
      );
      final updated = await itemRepo.getItemByBarcode('4800361397003');
      expect(updated!.quantity, 99);

      await itemRepo.deleteItem('test-item-1');
      expect((await itemRepo.getAllItems()).length, 1);
    });

    test('keyword search matches name fragments', () async {
      final results = await itemRepo.searchItemsByKeywords(['kopiko']);
      expect(results, hasLength(1));
      expect(results.first.id, 'test-item-2');
    });

    test('getItemsPaged supports pagination and count', () async {
      final page1 = await itemRepo.getItemsPaged(limit: 1, offset: 0);
      expect(page1.length, 1);
      expect(page1.first.name, startsWith('Bear'));

      final page2 = await itemRepo.getItemsPaged(limit: 1, offset: 1);
      expect(page2.length, 1);
      expect(page2.first.name, 'Kopiko Blanca');

      final count = await itemRepo.getItemsCount();
      expect(count, 2);

      final filteredCount = await itemRepo.getItemsCount(query: 'Kopiko');
      expect(filteredCount, 1);
    });
  });

  group('SalesRepository', () {
    test('checkout decrements stock atomically and records sales', () async {
      final item = (await itemRepo.getAllItems()).firstWhere(
        (i) => i.id == 'test-item-1',
      );

      await salesRepo.processCheckout([
        (
          item: item,
          quantitySold: 4,
          quickLabel: null,
          unitPrice: item.price,
          unitCost: item.costPrice,
        ),
      ]);

      final after = await itemRepo.getItemByBarcode(item.barcode!);
      expect(after!.quantity, item.quantity - 4);

      final stats = await salesRepo.getDashboardStats();
      expect(stats.todaysRevenue, 4 * item.price);
    });

    test('checkout rejects overselling without side effects', () async {
      final item = (await itemRepo.getAllItems()).firstWhere(
        (i) => i.id == 'test-item-1',
      );

      expect(
        () => salesRepo.processCheckout([
          (
            item: item,
            quantitySold: item.quantity + 10,
            quickLabel: null,
            unitPrice: item.price,
            unitCost: item.costPrice,
          ),
        ]),
        throwsStateError,
      );

      final after = await itemRepo.getItemByBarcode(item.barcode!);
      expect(after!.quantity, item.quantity);
    });

    test('monthly summary aggregates seeded sales', () async {
      final now = DateTime.now();
      await db.insert('sales', {
        'id': 'sale-1',
        'item_id': 'test-item-1',
        'quantity_sold': 2,
        'total_price': 30.0,
        'sold_at': now.toIso8601String(),
      });
      await db.insert('sales', {
        'id': 'sale-2',
        'item_id': 'test-item-2',
        'quantity_sold': 1,
        'total_price': 8.0,
        'sold_at': now.toIso8601String(),
      });

      final summary = await salesRepo.getMonthlySummary(now.year, now.month);
      expect(summary.revenue, 38.0);
      expect(summary.units, 3);
      expect(summary.transactions, 2);

      final daily = await salesRepo.getDailySalesForMonth(
        now.year,
        now.month,
      );
      expect(daily, hasLength(1));
      expect(daily.first.total, 38.0);
    });

    test('weekly buckets cover the last 28 days', () async {
      final buckets = await salesRepo.getWeeklySalesBuckets();
      expect(buckets.length, 4);
    });

    test('checkout groups all lines under one transaction id', () async {
      final items = await itemRepo.getAllItems();
      final before = await salesRepo.getTransactions();
      expect(before, isEmpty);

      await salesRepo.processCheckout([
        (
          item: items[0],
          quantitySold: 2,
          quickLabel: null,
          unitPrice: items[0].price,
          unitCost: items[0].costPrice,
        ),
        (
          item: items[1],
          quantitySold: 1,
          quickLabel: null,
          unitPrice: items[1].price,
          unitCost: items[1].costPrice,
        ),
      ]);

      final transactions = await salesRepo.getTransactions();
      expect(transactions, hasLength(1));
      expect(transactions.first.lineCount, 2);
      expect(transactions.first.total, closeTo(items[0].price * 2 + items[1].price, 0.001));

      final lines = await salesRepo.getTransactionLines(
        transactions.first.transactionId,
      );
      expect(lines, hasLength(2));

      // Legacy rows without a transaction id are excluded from history.
      await db.insert('sales', {
        'id': 'legacy-1',
        'item_id': items[0].id,
        'quantity_sold': 1,
        'total_price': 15.0,
        'sold_at': DateTime.now().toIso8601String(),
      });
      expect((await salesRepo.getTransactions()).length, 1);
    });

    test('voiding restores stock and hides the sale from reports', () async {
      final item = await itemRepo.getItemByBarcode('4800361397003');
      final originalStock = item!.quantity;

      await salesRepo.processCheckout([
        (
          item: item,
          quantitySold: 3,
          quickLabel: null,
          unitPrice: item.price,
          unitCost: item.costPrice,
        ),
      ]);
      expect(
        (await itemRepo.getItemByBarcode(item.barcode!))!.quantity,
        originalStock - 3,
      );

      var summary = await salesRepo.getMonthlySummary(
        DateTime.now().year,
        DateTime.now().month,
      );
      expect(summary.revenue, closeTo(45.0, 0.001));

      final transaction = (await salesRepo.getTransactions()).single;
      expect(await salesRepo.voidTransaction(transaction.transactionId), isTrue);
      expect(
        await salesRepo.voidTransaction(transaction.transactionId),
        isFalse,
      ); // double void is a no-op

      // Stock restored.
      expect(
        (await itemRepo.getItemByBarcode(item.barcode!))!.quantity,
        originalStock,
      );

      // Excluded from reports.
      summary = await salesRepo.getMonthlySummary(
        DateTime.now().year,
        DateTime.now().month,
      );
      expect(summary.revenue, 0.0);
      expect((await salesRepo.getTransactions()), isEmpty);
      expect(await salesRepo.getTransactionLines(transaction.transactionId), isEmpty);
    });

    test('checkout with ad-hoc quick item computes revenue and profit', () async {
      await salesRepo.processCheckout([
        (
          item: null,
          quantitySold: 2,
          quickLabel: 'Loose Candy',
          unitPrice: 5.0,
          unitCost: 3.0,
        ),
      ]);

      final stats = await salesRepo.getDashboardStats();
      expect(stats.todaysRevenue, 10.0);
      expect(stats.todaysProfit, 4.0); // (5 - 3) * 2 = 4

      final transactions = await salesRepo.getTransactions();
      expect(transactions, hasLength(1));
      expect(transactions.first.total, 10.0);
    });
  });

  group('CartProvider', () {
    test('add respects stock limits', () {
      final scarce = makeItem(id: 'scarce', name: 'Magic Flakes', quantity: 2);

      expect(cart.addItem(scarce), isTrue);
      expect(cart.addItem(scarce), isTrue);
      expect(cart.addItem(scarce), isFalse);
      expect(cart.total, 2 * scarce.price);
    });

    test('remove and clear reset state', () {
      final item = makeItem();
      cart.addItem(item);
      cart.removeLine(item.id);
      expect(cart.isEmpty, isTrue);

      cart.addItem(item);
      cart.clear();
      expect(cart.isEmpty, isTrue);
      expect(cart.status, CheckoutStatus.idle);
    });

    test('checkout succeeds and clears the cart', () async {
      final item = makeItem();
      cart.addItem(item);
      cart.addItem(item);

      final success = await cart.checkout();

      expect(success, isTrue);
      expect(cart.isEmpty, isTrue);
      expect(cart.status, CheckoutStatus.success);

      final after = await itemRepo.getItemByBarcode(item.barcode!);
      expect(after!.quantity, item.quantity - 2);
    });
  });
}
