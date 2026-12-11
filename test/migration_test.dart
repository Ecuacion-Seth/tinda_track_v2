import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tinda_track_v2/db/database_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('migrating from v3 schema to v4 adds cost_total, cost_price and preserves data', () async {
    final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    DatabaseHelper.injectDatabase(db);

    // 1. Seed v3 schema
    await db.execute(
      'CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
    );
    await db.execute('''
      CREATE TABLE items (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category_id TEXT NOT NULL,
        price REAL NOT NULL,
        quantity INTEGER NOT NULL,
        barcode TEXT,
        image_path TEXT,
        low_stock_threshold INTEGER DEFAULT 5,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE sales (
        id TEXT PRIMARY KEY,
        item_id TEXT NOT NULL,
        quantity_sold INTEGER NOT NULL,
        total_price REAL NOT NULL,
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

    // Insert legacy v3 test rows
    await db.insert('categories', {'id': 'cat_1', 'name': 'Snacks'});
    await db.insert('items', {
      'id': 'item_1',
      'name': 'Piattos',
      'category_id': 'cat_1',
      'price': 18.0,
      'quantity': 20,
      'barcode': '4800016252015',
      'updated_at': '2026-01-01T00:00:00.000',
    });
    await db.insert('sales', {
      'id': 'sale_1',
      'item_id': 'item_1',
      'quantity_sold': 2,
      'total_price': 36.0,
      'sold_at': '2026-01-02T12:00:00.000',
      'transaction_id': 'txn_1',
      'voided': 0,
    });

    // 2. Perform upgrade from v3 to v4
    await DatabaseHelper.instance.upgradeSchema(db, 3, 4);
    await DatabaseHelper.instance.verifySchemaIntegrity(db);

    // 3. Verify columns in sales and items
    final salesInfo = await db.rawQuery('PRAGMA table_info(sales)');
    final salesColNames = salesInfo.map((c) => c['name'] as String).toSet();
    expect(salesColNames.contains('cost_total'), isTrue);

    final itemsInfo = await db.rawQuery('PRAGMA table_info(items)');
    final itemsColNames = itemsInfo.map((c) => c['name'] as String).toSet();
    expect(itemsColNames.contains('cost_price'), isTrue);
    expect(itemsColNames.contains('expiration_date'), isTrue);

    // 4. Verify existing legacy data is intact
    final items = await db.query('items');
    expect(items.length, 1);
    expect(items.first['name'], 'Piattos');
    expect(items.first['cost_price'], 0.0);

    final sales = await db.query('sales');
    expect(sales.length, 1);
    expect(sales.first['total_price'], 36.0);
    expect(sales.first['cost_total'], 0.0);

    // 5. Verify new tables exist and are operable
    final customers = await db.query('customers');
    expect(customers, isEmpty);
    final stockMovements = await db.query('stock_movements');
    expect(stockMovements, isEmpty);

    // 6. Perform upgrade from v4 to v5
    await DatabaseHelper.instance.upgradeSchema(db, 4, 5);
    await DatabaseHelper.instance.verifySchemaIntegrity(db);

    final v5SalesInfo = await db.rawQuery('PRAGMA table_info(sales)');
    final v5SalesColNames = v5SalesInfo.map((c) => c['name'] as String).toSet();
    expect(v5SalesColNames.contains('quick_label'), isTrue);
    expect(v5SalesColNames.contains('discount_amount'), isTrue);
    final v5ItemCols = (await db.rawQuery('PRAGMA table_info(items)'))
        .map((c) => c['name'] as String)
        .toSet();
    expect(v5ItemCols.containsAll({'parent_item_id', 'pieces_per_unit'}), isTrue);

    // v6: the legacy NOT NULL on sales.item_id is dropped (quick items have
    // no catalog item), and existing rows survive the table rebuild.
    final itemIdCol = v5SalesInfo.firstWhere((c) => c['name'] == 'item_id');
    expect(itemIdCol['notnull'], 0);
    expect((await db.query('sales')).single['transaction_id'], 'txn_1');
    await db.insert('sales', {
      'id': 'quick_1',
      'item_id': null,
      'quick_label': 'Ice Candy',
      'quantity_sold': 1,
      'total_price': 5.0,
      'sold_at': '2026-01-03T12:00:00.000',
      'transaction_id': 'txn_2',
    });
    expect((await db.query('sales')).length, 2);

    // v7: the fuller default category set is added, the store's own
    // "Snacks" (cat_1) is kept and not duplicated, and items don't move.
    final cats = await db.query('categories');
    final names = cats.map((c) => c['name'] as String).toList();
    expect(names.where((n) => n == 'Snacks').length, 1);
    expect(cats.firstWhere((c) => c['name'] == 'Snacks')['id'], 'cat_1');
    expect(
      names.toSet().containsAll(
        DatabaseHelper.defaultCategories.values.toSet()..remove('Snacks'),
      ),
      isTrue,
    );
    expect(
      (await db.query('items')).every((i) => i['category_id'] == 'cat_1'),
      isTrue,
    );

    await db.close();
  });
}
