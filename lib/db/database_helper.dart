import 'dart:io';
import 'dart:math';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'daos/customer_dao.dart';
import 'daos/item_dao.dart';
import 'daos/sales_dao.dart';
import 'daos/stock_movement_dao.dart';

/// Raw SQLite layer. Responsible for schema definitions, migrations, seeding,
/// and coordinating domain-specific Data Access Objects (DAOs).
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  final _uuid = const Uuid();

  late final ItemDao itemDao = ItemDao(() => database);
  late final SalesDao salesDao = SalesDao(() => database);
  late final CustomerDao customerDao = CustomerDao(() => database);
  late final StockMovementDao stockMovementDao =
      StockMovementDao(() => database);

  DatabaseHelper._init();

  /// Test hook: allows injecting a database factory (sqflite_common_ffi).
  static void injectDatabase(Database db) {
    _database = db;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('tindatrack.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    // Defensive pre-migration snapshot
    final file = File(path);
    if (await file.exists()) {
      try {
        final snapshotPath = join(dbPath, 'tindatrack_pre_migration.db');
        await file.copy(snapshotPath);
      } catch (_) {
        // Non-blocking snapshot fallback
      }
    }

    final db = await openDatabase(
      path,
      version: 5,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
    await verifySchemaIntegrity(db);
    return db;
  }

  Future<void> _upgradeDB(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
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
      await seedSeasonalData(db);
    }
    if (oldVersion < 3) {
      // Receipt grouping + soft-void support for sales history.
      await db.execute(
        'ALTER TABLE sales ADD COLUMN transaction_id TEXT',
      );
      await db.execute(
        'ALTER TABLE sales ADD COLUMN voided INTEGER DEFAULT 0',
      );
      await db.execute(
        'CREATE INDEX idx_sales_transaction ON sales (transaction_id)',
      );
    }
    if (oldVersion < 4) {
      // v4: cost price, expiration dates, customers, debt logs, stock movements.
      await db.execute(
        'ALTER TABLE items ADD COLUMN cost_price REAL DEFAULT 0.0',
      );
      await db.execute(
        'ALTER TABLE items ADD COLUMN expiration_date TEXT',
      );
      await db.execute(
        'ALTER TABLE sales ADD COLUMN cost_total REAL DEFAULT 0.0',
      );
      await _createCustomerTables(db);
      await _createStockMovementsTable(db);
    }
    if (oldVersion < 5) {
      // v5: quick_label for ad-hoc quick items on sales receipts.
      final salesCols = await db.rawQuery('PRAGMA table_info(sales)');
      final hasQuickLabel = salesCols.any((c) => c['name'] == 'quick_label');
      if (!hasQuickLabel) {
        await db.execute(
          'ALTER TABLE sales ADD COLUMN quick_label TEXT',
        );
      }
    }
  }

  /// Defensive self-healing check: verifies critical columns exist in the active schema
  /// and automatically adds missing columns without crashing or losing data.
  Future<void> verifySchemaIntegrity(Database db) async {
    try {
      final salesCols = await db.rawQuery('PRAGMA table_info(sales)');
      final hasCostTotal = salesCols.any((c) => c['name'] == 'cost_total');
      if (!hasCostTotal) {
        await db.execute(
          'ALTER TABLE sales ADD COLUMN cost_total REAL DEFAULT 0.0',
        );
      }
      final hasTransactionId =
          salesCols.any((c) => c['name'] == 'transaction_id');
      if (!hasTransactionId) {
        await db.execute('ALTER TABLE sales ADD COLUMN transaction_id TEXT');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_sales_transaction ON sales (transaction_id)',
        );
      }
      final hasVoided = salesCols.any((c) => c['name'] == 'voided');
      if (!hasVoided) {
        await db
            .execute('ALTER TABLE sales ADD COLUMN voided INTEGER DEFAULT 0');
      }
      final hasDiscountAmount =
          salesCols.any((c) => c['name'] == 'discount_amount');
      if (!hasDiscountAmount) {
        await db.execute(
          'ALTER TABLE sales ADD COLUMN discount_amount REAL DEFAULT 0.0',
        );
      }
      final hasQuickLabel = salesCols.any((c) => c['name'] == 'quick_label');
      if (!hasQuickLabel) {
        await db.execute('ALTER TABLE sales ADD COLUMN quick_label TEXT');
      }

      final itemCols = await db.rawQuery('PRAGMA table_info(items)');
      final hasCostPrice = itemCols.any((c) => c['name'] == 'cost_price');
      if (!hasCostPrice) {
        await db.execute(
          'ALTER TABLE items ADD COLUMN cost_price REAL DEFAULT 0.0',
        );
      }
      final hasExpirationDate =
          itemCols.any((c) => c['name'] == 'expiration_date');
      if (!hasExpirationDate) {
        await db.execute('ALTER TABLE items ADD COLUMN expiration_date TEXT');
      }
      final hasParentItemId =
          itemCols.any((c) => c['name'] == 'parent_item_id');
      if (!hasParentItemId) {
        await db.execute('ALTER TABLE items ADD COLUMN parent_item_id TEXT');
      }
      final hasPiecesPerUnit =
          itemCols.any((c) => c['name'] == 'pieces_per_unit');
      if (!hasPiecesPerUnit) {
        await db.execute(
          'ALTER TABLE items ADD COLUMN pieces_per_unit INTEGER DEFAULT 1',
        );
      }

      await _createCustomerTables(db);
      await _createStockMovementsTable(db);
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
    } catch (_) {
      // Non-blocking in case tables are not yet created
    }
  }

  /// Test helper: creates full v5 tables.
  Future<void> createSchema(Database db) => _createDB(db, 5);

  /// Test helper: triggers upgrade logic.
  Future<void> upgradeSchema(Database db, int oldVersion, int newVersion) =>
      _upgradeDB(db, oldVersion, newVersion);

  Future<void> _createDB(Database db, int version) async {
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
        pieces_per_unit INTEGER DEFAULT 1,
        FOREIGN KEY (category_id) REFERENCES categories (id)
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
        voided INTEGER DEFAULT 0,
        FOREIGN KEY (item_id) REFERENCES items (id)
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

    await _createCustomerTables(db);
    await _createStockMovementsTable(db);
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await seedDatabase(db);
    await seedSeasonalData(db);
  }

  Future<void> _createCustomerTables(Database db) async {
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
  }

  Future<void> _createStockMovementsTable(Database db) async {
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
  }

  String newId() => _uuid.v4();

  // ------------------------------------------------------------------
  // Seed data
  // ------------------------------------------------------------------

  Future<void> seedSeasonalData(Database db) async {
    final seasons = [
      ('New Year Recovery', 'Instant Noodles', 'Daily Essentials', 1, 2, 2),
      ("Valentine's Day", 'Chocolates', 'Snacks', 2, 3, 3),
      ('Holy Week Prep', 'Sardines & Tuna', 'Canned Goods', 3, 2, 4),
      ('Summer Heat', 'Cold Drinks', 'Beverages', 4, 3, 2),
      ('Flores de Mayo', 'Snacks & Juices', 'Snacks', 5, 2, 2),
      ('Back to School', 'Skyflakes & Bear Brand', 'Snacks', 6, 3, 4),
      ('Rainy Season', 'Instant Coffee', 'Beverages', 7, 2, 2),
      ('Mid-Year Replenish', 'Rice & Noodles', 'Daily Essentials', 8, 1, 1),
      ('Ber Months Start', 'Noche Buena Staples', 'Canned Goods', 9, 2, 4),
      ('Pre-Undas Prep', 'Candles & Travel Snacks', 'Daily Essentials', 10, 3, 3),
      ('Undas & Holiday Ramp', 'Evap & Condensed Milk', 'Canned Goods', 11, 3, 4),
      ('Christmas Peak', 'Fruit Cocktail & Softdrinks', 'Beverages', 12, 3, 4),
    ];

    for (final (event, prod, cat, month, urgency, weeks) in seasons) {
      await db.insert('seasonal_recommendations', {
        'id': newId(),
        'month': month,
        'event_name': event,
        'product_name': prod,
        'category': cat,
        'reason': 'Seasonal demand spike expected.',
        'urgency': urgency,
        'weeks_before': weeks,
      });
    }
  }

  Future<void> seedDatabase(Database db) async {
    final categories = {
      'cat_drinks': 'Beverages',
      'cat_snacks': 'Snacks',
      'cat_canned': 'Canned Goods',
      'cat_essentials': 'Daily Essentials',
    };

    for (final entry in categories.entries) {
      await db.insert('categories', {'id': entry.key, 'name': entry.value});
    }

    final now = DateTime.now().toIso8601String();
    // (name, categoryId, price, costPrice, qty, barcode)
    final items = [
      ('Bear Brand Swak 33g', 'cat_drinks', 15.0, 10.0, 45, '4800361397003'),
      ('Milo Sachet 24g', 'cat_drinks', 10.0, 7.0, 60, '4800361365286'),
      ('Skyflakes Crackers', 'cat_snacks', 8.0, 5.0, 100, '4800016644445'),
      ('Piattos Cheese', 'cat_snacks', 18.0, 12.0, 25, '4800016252015'),
      ('Lucky Me Pancit Canton Original', 'cat_essentials', 16.0, 11.0, 40, ''),
      ('Lucky Me Pancit Canton Chilimansi', 'cat_essentials', 16.0, 11.0, 50, ''),
      ('Century Tuna Flakes in Oil 155g', 'cat_canned', 35.0, 25.0, 15, ''),
      ('555 Sardines in Tomato Sauce', 'cat_canned', 22.0, 15.0, 30, ''),
      ('Nescafe Original Sachet', 'cat_drinks', 7.0, 4.5, 80, ''),
      ('Kopiko Blanca', 'cat_drinks', 8.0, 5.0, 70, ''),
      ('Magic Flakes', 'cat_snacks', 8.0, 5.0, 4, ''),
      ('Fita Crackers', 'cat_snacks', 8.0, 5.0, 20, ''),
      ('Coke Mismo', 'cat_drinks', 20.0, 13.0, 24, ''),
      ('Sprite Mismo', 'cat_drinks', 20.0, 13.0, 12, ''),
      ('Datu Puti Vinegar 200ml', 'cat_essentials', 15.0, 10.0, 10, ''),
      ('Silver Swan Soy Sauce 200ml', 'cat_essentials', 15.0, 10.0, 3, ''),
    ];

    for (final (name, cat, price, cost, qty, barcode) in items) {
      await db.insert('items', {
        'id': newId(),
        'name': name,
        'category_id': cat,
        'price': price,
        'cost_price': cost,
        'quantity': qty,
        'barcode': barcode.isEmpty ? null : barcode,
        'image_path': null,
        'low_stock_threshold': 5,
        'updated_at': now,
        'expiration_date': null,
      });
    }

    final random = Random();
    final itemIds =
        (await db.query('items', columns: ['id', 'price', 'cost_price']))
            .toList();

    for (int i = 89; i >= 0; i--) {
      final date = DateTime.now().subtract(Duration(days: i));
      final isWeekend =
          date.weekday == DateTime.saturday ||
          date.weekday == DateTime.sunday;
      // Payday boost on 15th and end of month
      final lastDayOfMonth = DateTime(date.year, date.month + 1, 0).day;
      final isPayday = date.day == 15 || date.day >= (lastDayOfMonth - 1);
      int salesCount = isWeekend
          ? 8 + random.nextInt(6)
          : 4 + random.nextInt(4);
      if (isPayday) salesCount += 4;
      if (date.month == 12) salesCount += 3;

      for (int s = 0; s < salesCount; s++) {
        final itemRow = itemIds[random.nextInt(itemIds.length)];
        final itemId = itemRow['id'] as String;
        final price = (itemRow['price'] as num).toDouble();
        final cost = (itemRow['cost_price'] as num).toDouble();
        final qty = 1 + random.nextInt(3);
        await db.insert('sales', {
          'id': newId(),
          'item_id': itemId,
          'quantity_sold': qty,
          'total_price': qty * price,
          'cost_total': qty * cost,
          'sold_at': date.toIso8601String(),
        });
      }
    }
  }

  // ------------------------------------------------------------------
  // Item DAO delegates
  // ------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getAllItems() => itemDao.getAllItems();

  Future<List<Map<String, dynamic>>> getItemsPaged({
    int limit = 50,
    int offset = 0,
    String? categoryId,
    String? query,
  }) =>
      itemDao.getItemsPaged(
        limit: limit,
        offset: offset,
        categoryId: categoryId,
        query: query,
      );

  Future<int> getItemsCount({String? categoryId, String? query}) =>
      itemDao.getItemsCount(categoryId: categoryId, query: query);

  Future<int> insertItem(Map<String, dynamic> itemMap) =>
      itemDao.insertItem(itemMap);

  Future<int> updateItem(Map<String, dynamic> itemMap) =>
      itemDao.updateItem(itemMap);

  Future<int> deleteItem(String id) => itemDao.deleteItem(id);

  Future<Map<String, dynamic>?> getItemByBarcode(String barcode) =>
      itemDao.getItemByBarcode(barcode);

  Future<Map<String, dynamic>?> getItemById(String id) =>
      itemDao.getItemById(id);

  Future<List<Map<String, dynamic>>> searchItemsByKeywords(
    List<String> keywords,
  ) =>
      itemDao.searchItemsByKeywords(keywords);

  Future<List<Map<String, dynamic>>> getExpiringItems({int daysAhead = 7}) =>
      itemDao.getExpiringItems(daysAhead: daysAhead);

  Future<List<Map<String, dynamic>>> getCategories() =>
      itemDao.getCategories();

  Future<int> getTotalItemsCount() => itemDao.getTotalItemsCount();

  Future<int> getLowStockCount() => itemDao.getLowStockCount();

  Future<int> getExpiringItemCount({int daysAhead = 7}) =>
      itemDao.getExpiringItemCount(daysAhead: daysAhead);

  // ------------------------------------------------------------------
  // Sales DAO delegates
  // ------------------------------------------------------------------

  Future<String> processCheckout(
    List<({Map<String, dynamic> itemMap, Map<String, dynamic> saleMap})> ops, {
    String? debtCustomerId,
    String? debtNote,
  }) =>
      salesDao.processCheckout(
        ops,
        debtCustomerId: debtCustomerId,
        debtNote: debtNote,
      );

  Future<List<Map<String, dynamic>>> getTransactions({int limit = 100}) =>
      salesDao.getTransactions(limit: limit);

  Future<List<Map<String, dynamic>>> getTransactionLines(
    String transactionId,
  ) =>
      salesDao.getTransactionLines(transactionId);

  Future<int> voidTransaction(String transactionId) =>
      salesDao.voidTransaction(transactionId);

  Future<List<Map<String, dynamic>>> getSalesForExport() =>
      salesDao.getSalesForExport();

  Future<double> getTodaysRevenue() => salesDao.getTodaysRevenue();

  Future<double> getTodaysProfit() => salesDao.getTodaysProfit();

  Future<List<Map<String, dynamic>>> getSalesLast7Days() =>
      salesDao.getSalesLast7Days();

  Future<List<Map<String, dynamic>>> getSalesLast28Days() =>
      salesDao.getSalesLast28Days();

  Future<List<Map<String, dynamic>>> getItemVelocity() =>
      salesDao.getItemVelocity();

  Future<List<Map<String, dynamic>>> getSeasonalRecommendations(int month) =>
      salesDao.getSeasonalRecommendations(month);

  Future<Map<String, dynamic>> getMonthlySalesSummary(int year, int month) =>
      salesDao.getMonthlySalesSummary(year, month);

  Future<Map<String, dynamic>?> getTopItemForMonth(int year, int month) =>
      salesDao.getTopItemForMonth(year, month);

  Future<List<Map<String, dynamic>>> getDailySalesForMonth(
    int year,
    int month,
  ) =>
      salesDao.getDailySalesForMonth(year, month);

  // ------------------------------------------------------------------
  // Customer DAO delegates
  // ------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getAllCustomers() =>
      customerDao.getAllCustomers();

  Future<int> insertCustomer(Map<String, dynamic> customerMap) =>
      customerDao.insertCustomer(customerMap);

  Future<int> updateCustomer(Map<String, dynamic> customerMap) =>
      customerDao.updateCustomer(customerMap);

  Future<int> deleteCustomer(String id) => customerDao.deleteCustomer(id);

  Future<List<Map<String, dynamic>>> getDebtLogsForCustomer(
    String customerId,
  ) =>
      customerDao.getDebtLogsForCustomer(customerId);

  Future<void> recordDebtTransaction({
    required String customerId,
    required double amount,
    required String type,
    String? transactionId,
    String? note,
  }) =>
      customerDao.recordDebtTransaction(
        customerId: customerId,
        amount: amount,
        type: type,
        transactionId: transactionId,
        note: note,
      );

  // ------------------------------------------------------------------
  // Stock Movement DAO delegates
  // ------------------------------------------------------------------

  Future<void> addStockMovement({
    required String itemId,
    required int qtyChange,
    double costPerUnit = 0.0,
    String? supplierName,
    required String reason,
  }) =>
      stockMovementDao.addStockMovement(
        itemId: itemId,
        qtyChange: qtyChange,
        costPerUnit: costPerUnit,
        supplierName: supplierName,
        reason: reason,
      );

  Future<void> recordStockMovement({
    required String itemId,
    required int qtyChange,
    double costPerUnit = 0.0,
    String? supplierName,
    required String reason,
  }) =>
      stockMovementDao.recordStockMovement(
        itemId: itemId,
        qtyChange: qtyChange,
        costPerUnit: costPerUnit,
        supplierName: supplierName,
        reason: reason,
      );

  Future<int> restockItem({
    required String itemId,
    required int addedQty,
    double? costPerUnit,
    String? supplierName,
    String reason = 'Restock',
  }) =>
      stockMovementDao.restockItem(
        itemId: itemId,
        addedQty: addedQty,
        costPerUnit: costPerUnit,
        supplierName: supplierName,
        reason: reason,
      );

  Future<List<Map<String, dynamic>>> getStockMovements({
    String? itemId,
    int limit = 100,
  }) =>
      stockMovementDao.getStockMovements(itemId: itemId, limit: limit);

  Future<List<Map<String, dynamic>>> getStockMovementsWithDetails({
    String? itemId,
    int limit = 100,
  }) =>
      stockMovementDao.getStockMovementsWithDetails(
        itemId: itemId,
        limit: limit,
      );

  Future<void> unpackTingiBox({
    required String parentItemId,
    required String childItemId,
    required int boxCount,
    required int piecesPerUnit,
    required String parentName,
    required String childName,
  }) =>
      stockMovementDao.unpackTingiBox(
        parentItemId: parentItemId,
        childItemId: childItemId,
        boxCount: boxCount,
        piecesPerUnit: piecesPerUnit,
        parentName: parentName,
        childName: childName,
      );

  // ------------------------------------------------------------------
  // App Settings (Key-Value)
  // ------------------------------------------------------------------

  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return rows.first['value'] as String?;
    }
    return null;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------
  // Data management
  // ------------------------------------------------------------------

  /// Wipes all store data (items + sales) while keeping categories, so the
  /// app can go from demo seed to a clean production start.
  Future<void> clearStoreData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('sales');
      await txn.delete('stock_movements');
      await txn.delete('debt_logs');
      await txn.delete('customers');
      await txn.delete('items');
    });
  }

  /// Returns the path of the underlying SQLite database file (for backup).
  Future<String> getDatabasePath() async {
    final dbPath = await getDatabasesPath();
    return join(dbPath, 'tindatrack.db');
  }
}
