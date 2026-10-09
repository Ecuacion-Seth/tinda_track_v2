import 'dart:io';
import 'dart:math';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Raw SQLite layer. All SQL lives here; repositories call into this class.
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  final _uuid = const Uuid();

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
      version: 4,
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
      final hasTransactionId = salesCols.any((c) => c['name'] == 'transaction_id');
      if (!hasTransactionId) {
        await db.execute('ALTER TABLE sales ADD COLUMN transaction_id TEXT');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_sales_transaction ON sales (transaction_id)',
        );
      }
      final hasVoided = salesCols.any((c) => c['name'] == 'voided');
      if (!hasVoided) {
        await db.execute('ALTER TABLE sales ADD COLUMN voided INTEGER DEFAULT 0');
      }
      final hasDiscountAmount = salesCols.any((c) => c['name'] == 'discount_amount');
      if (!hasDiscountAmount) {
        await db.execute(
          'ALTER TABLE sales ADD COLUMN discount_amount REAL DEFAULT 0.0',
        );
      }

      final itemCols = await db.rawQuery('PRAGMA table_info(items)');
      final hasCostPrice = itemCols.any((c) => c['name'] == 'cost_price');
      if (!hasCostPrice) {
        await db.execute(
          'ALTER TABLE items ADD COLUMN cost_price REAL DEFAULT 0.0',
        );
      }
      final hasExpirationDate = itemCols.any((c) => c['name'] == 'expiration_date');
      if (!hasExpirationDate) {
        await db.execute('ALTER TABLE items ADD COLUMN expiration_date TEXT');
      }
      final hasParentItemId = itemCols.any((c) => c['name'] == 'parent_item_id');
      if (!hasParentItemId) {
        await db.execute('ALTER TABLE items ADD COLUMN parent_item_id TEXT');
      }
      final hasPiecesPerUnit = itemCols.any((c) => c['name'] == 'pieces_per_unit');
      if (!hasPiecesPerUnit) {
        await db.execute('ALTER TABLE items ADD COLUMN pieces_per_unit INTEGER DEFAULT 1');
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

  /// Test helper: creates full v4 tables.
  Future<void> createSchema(Database db) => _createDB(db, 4);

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
      // Payday boost on 15th and last day of month
      final isPayday = date.day == 15 || date.day == date.month;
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
  // Items
  // ------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getAllItems() async {
    final db = await database;
    return db.query('items', orderBy: 'name ASC');
  }

  Future<List<Map<String, dynamic>>> getItemsPaged({
    int limit = 50,
    int offset = 0,
    String? categoryId,
    String? query,
  }) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];

    if (categoryId != null && categoryId.isNotEmpty) {
      whereClauses.add('category_id = ?');
      whereArgs.add(categoryId);
    }
    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim().toLowerCase()}%';
      whereClauses.add('(LOWER(name) LIKE ? OR LOWER(barcode) LIKE ?)');
      whereArgs.addAll([q, q]);
    }

    final whereString = whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null;
    return db.query(
      'items',
      where: whereString,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'name ASC',
      limit: limit,
      offset: offset,
    );
  }

  Future<int> getItemsCount({String? categoryId, String? query}) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];

    if (categoryId != null && categoryId.isNotEmpty) {
      whereClauses.add('category_id = ?');
      whereArgs.add(categoryId);
    }
    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim().toLowerCase()}%';
      whereClauses.add('(LOWER(name) LIKE ? OR LOWER(barcode) LIKE ?)');
      whereArgs.addAll([q, q]);
    }

    final whereString = whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as total FROM items${whereString != null ? ' WHERE $whereString' : ''}',
      whereArgs.isNotEmpty ? whereArgs : null,
    );
    return (result.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<int> insertItem(Map<String, dynamic> itemMap) async {
    final db = await database;
    return db.insert('items', itemMap);
  }

  Future<int> updateItem(Map<String, dynamic> itemMap) async {
    final db = await database;
    return db.update(
      'items',
      itemMap,
      where: 'id = ?',
      whereArgs: [itemMap['id']],
    );
  }

  Future<int> deleteItem(String id) async {
    final db = await database;
    return db.delete('items', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, dynamic>?> getItemByBarcode(String barcode) async {
    final db = await database;
    final result = await db.query(
      'items',
      where: 'barcode = ?',
      whereArgs: [barcode],
      limit: 1,
    );
    return result.isNotEmpty ? result.first : null;
  }

  Future<Map<String, dynamic>?> getItemById(String id) async {
    final db = await database;
    final result = await db.query(
      'items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return result.isNotEmpty ? result.first : null;
  }

  Future<List<Map<String, dynamic>>> searchItemsByKeywords(
    List<String> keywords,
  ) async {
    if (keywords.isEmpty) return [];
    final db = await database;

    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];

    for (var keyword in keywords) {
      final cleanKeyword = keyword.trim().toLowerCase();
      if (cleanKeyword.isEmpty) continue;

      whereClauses.add('(LOWER(i.name) LIKE ? OR LOWER(c.name) LIKE ?)');
      whereArgs.addAll(['%$cleanKeyword%', '%$cleanKeyword%']);
    }

    if (whereClauses.isEmpty) return [];

    final sql = '''
      SELECT DISTINCT i.*, c.name as category_name
      FROM items i
      LEFT JOIN categories c ON i.category_id = c.id
      WHERE ${whereClauses.join(' OR ')}
    ''';

    return db.rawQuery(sql, whereArgs);
  }

  /// Returns items expiring within [daysAhead] days.
  Future<List<Map<String, dynamic>>> getExpiringItems({
    int daysAhead = 7,
  }) async {
    final db = await database;
    final now = DateTime.now();
    final future = now.add(Duration(days: daysAhead)).toIso8601String();
    final today = now.toIso8601String().substring(0, 10);
    return db.rawQuery(
      '''
      SELECT * FROM items
      WHERE expiration_date IS NOT NULL
        AND expiration_date >= ?
        AND expiration_date <= ?
      ORDER BY expiration_date ASC
      ''',
      [today, future.substring(0, 10)],
    );
  }

  // ------------------------------------------------------------------
  // Categories
  // ------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getCategories() async {
    final db = await database;
    return db.query('categories', orderBy: 'name ASC');
  }

  // ------------------------------------------------------------------
  // Sales / checkout
  // ------------------------------------------------------------------

  /// Atomically decrements stock and records sales for each line. All rows
  /// of one checkout share a single transaction_id so they can be shown and
  /// voided as one receipt.
  Future<String> processCheckout(
    List<({Map<String, dynamic> itemMap, Map<String, dynamic> saleMap})> ops,
  ) async {
    final db = await database;
    final transactionId = newId();
    await db.transaction((txn) async {
      for (final op in ops) {
        op.saleMap['transaction_id'] = transactionId;
        if (op.itemMap.isNotEmpty) {
          // Catalog item — decrement stock.
          final count = await txn.update(
            'items',
            op.itemMap,
            where: 'id = ? AND quantity >= ?',
            whereArgs: [op.itemMap['id'], op.saleMap['quantity_sold']],
          );
          if (count == 0) {
            throw StateError(
              'Insufficient stock for item ${op.itemMap['id']}',
            );
          }
        }
        await txn.insert('sales', op.saleMap);

        if (op.itemMap.isNotEmpty && op.itemMap['id'] != null) {
          final qtySold = (op.saleMap['quantity_sold'] as num?)?.toInt() ?? 0;
          if (qtySold > 0) {
            final costTotal = (op.saleMap['cost_total'] as num?)?.toDouble() ?? 0.0;
            await txn.insert('stock_movements', {
              'id': newId(),
              'item_id': op.itemMap['id'],
              'qty_change': -qtySold,
              'cost_per_unit': costTotal > 0 ? (costTotal / qtySold) : 0.0,
              'supplier_name': null,
              'date': op.saleMap['sold_at'] ?? DateTime.now().toIso8601String(),
              'reason': 'Checkout Sale',
            });
          }
        }
      }
    });
    return transactionId;
  }

  // ------------------------------------------------------------------
  // Sales history
  // ------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getTransactions({int limit = 100}) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT transaction_id,
             MAX(sold_at) AS sold_at,
             SUM(total_price) AS total,
             COUNT(*) AS line_count
      FROM sales
      WHERE voided = 0 AND transaction_id IS NOT NULL
      GROUP BY transaction_id
      ORDER BY sold_at DESC
      LIMIT ?
    ''',
      [limit],
    );
  }

  Future<List<Map<String, dynamic>>> getTransactionLines(
    String transactionId,
  ) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT s.item_id, s.quantity_sold, s.total_price,
             COALESCE(i.name, 'Deleted item') AS name
      FROM sales s
      LEFT JOIN items i ON i.id = s.item_id
      WHERE s.transaction_id = ? AND s.voided = 0
      ORDER BY s.rowid ASC
    ''',
      [transactionId],
    );
  }

  /// Soft-voids a receipt: flags its lines, restores item stock.
  /// Returns the number of sale lines affected (0 if unknown id).
  Future<int> voidTransaction(String transactionId) async {
    final db = await database;
    return db.transaction((txn) async {
      final lines = await txn.query(
        'sales',
        columns: ['item_id', 'quantity_sold'],
        where: 'transaction_id = ? AND voided = 0',
        whereArgs: [transactionId],
      );
      if (lines.isEmpty) return 0;

      // Aggregate restored quantities per item (skip ad-hoc quick items).
      final restoreByItem = <String, int>{};
      for (final line in lines) {
        final itemId = line['item_id'] as String?;
        if (itemId == null) continue;
        final qty = (line['quantity_sold'] as num?)?.toInt() ?? 0;
        restoreByItem[itemId] = (restoreByItem[itemId] ?? 0) + qty;
      }
      for (final entry in restoreByItem.entries) {
        await txn.execute(
          'UPDATE items SET quantity = quantity + ? WHERE id = ?',
          [entry.value, entry.key],
        );
        await txn.insert('stock_movements', {
          'id': newId(),
          'item_id': entry.key,
          'qty_change': entry.value,
          'cost_per_unit': 0.0,
          'supplier_name': null,
          'date': DateTime.now().toIso8601String(),
          'reason': 'Sale Void Restore',
        });
      }

      final count = await txn.update(
        'sales',
        {'voided': 1},
        where: 'transaction_id = ? AND voided = 0',
        whereArgs: [transactionId],
      );
      return count;
    });
  }

  /// Flat sales rows for CSV export.
  Future<List<Map<String, dynamic>>> getSalesForExport() async {
    final db = await database;
    return db.rawQuery('''
      SELECT s.sold_at, s.transaction_id, COALESCE(i.name, 'Quick Item') AS item_name,
             c.name AS category_name, i.price AS unit_price,
             s.quantity_sold, s.total_price, s.voided
      FROM sales s
      LEFT JOIN items i ON i.id = s.item_id
      LEFT JOIN categories c ON c.id = i.category_id
      ORDER BY s.sold_at ASC
    ''');
  }

  // ------------------------------------------------------------------
  // Dashboard queries
  // ------------------------------------------------------------------

  Future<int> getTotalItemsCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) as count FROM items'),
        ) ??
        0;
  }

  Future<int> getLowStockCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) as count FROM items WHERE quantity <= low_stock_threshold',
          ),
        ) ??
        0;
  }

  Future<int> getExpiringItemCount({int daysAhead = 7}) async {
    final db = await database;
    final future =
        DateTime.now().add(Duration(days: daysAhead)).toIso8601String();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return Sqflite.firstIntValue(
          await db.rawQuery(
            '''
          SELECT COUNT(*) as count FROM items
          WHERE expiration_date IS NOT NULL
            AND expiration_date >= ?
            AND expiration_date <= ?
          ''',
            [today, future.substring(0, 10)],
          ),
        ) ??
        0;
  }

  Future<double> getTodaysRevenue() async {
    final db = await database;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final result = await db.rawQuery(
      'SELECT SUM(total_price) as total FROM sales WHERE voided = 0 AND sold_at LIKE ?',
      ['$today%'],
    );
    final total = result.first['total'];
    return total != null ? (total as num).toDouble() : 0.0;
  }

  /// Today's gross profit = revenue - COGS recorded at sale time.
  Future<double> getTodaysProfit() async {
    final db = await database;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final result = await db.rawQuery(
      '''
      SELECT SUM(s.total_price - COALESCE(s.cost_total, 0)) as profit
      FROM sales s
      WHERE s.voided = 0 AND s.sold_at LIKE ?
      ''',
      ['$today%'],
    );
    final profit = result.first['profit'];
    return profit != null ? (profit as num).toDouble() : 0.0;
  }

  Future<List<Map<String, dynamic>>> getSalesLast7Days() async {
    final db = await database;
    final sevenDaysAgo = DateTime.now()
        .subtract(const Duration(days: 6))
        .toIso8601String()
        .substring(0, 10);
    return db.rawQuery(
      'SELECT sold_at, SUM(total_price) as daily_total FROM sales WHERE voided = 0 AND sold_at >= ? GROUP BY SUBSTR(sold_at, 1, 10) ORDER BY sold_at ASC',
      [sevenDaysAgo],
    );
  }

  Future<List<Map<String, dynamic>>> getSalesLast28Days() async {
    final db = await database;
    final pastDate = DateTime.now()
        .subtract(const Duration(days: 28))
        .toIso8601String()
        .substring(0, 10);
    return db.rawQuery(
      '''
      SELECT s.item_id, s.quantity_sold, s.sold_at
      FROM sales s
      WHERE s.voided = 0 AND s.sold_at >= ?
    ''',
      [pastDate],
    );
  }

  Future<List<Map<String, dynamic>>> getItemVelocity() async {
    final db = await database;
    final sevenDaysAgo = DateTime.now()
        .subtract(const Duration(days: 7))
        .toIso8601String()
        .substring(0, 10);
    return db.rawQuery(
      '''
      SELECT i.name, i.quantity, COALESCE(SUM(s.quantity_sold), 0) as weekly_sales
      FROM items i
      LEFT JOIN sales s ON s.item_id = i.id AND s.voided = 0 AND s.sold_at >= ?
      GROUP BY i.id
      ORDER BY weekly_sales DESC
    ''',
      [sevenDaysAgo],
    );
  }

  Future<List<Map<String, dynamic>>> getSeasonalRecommendations(
    int month,
  ) async {
    final db = await database;
    int nextMonth = month == 12 ? 1 : month + 1;
    return db.query(
      'seasonal_recommendations',
      where: 'month IN (?, ?)',
      whereArgs: [month, nextMonth],
    );
  }

  // ------------------------------------------------------------------
  // Monthly report queries
  // ------------------------------------------------------------------

  Future<Map<String, dynamic>> getMonthlySalesSummary(
    int year,
    int month,
  ) async {
    final db = await database;
    final likeString = '$year-${month.toString().padLeft(2, '0')}-%';
    final res = await db.rawQuery(
      '''
      SELECT SUM(total_price) as revenue,
             SUM(COALESCE(cost_total, 0)) as cogs,
             SUM(quantity_sold) as units,
             COUNT(id) as trans_count
      FROM sales WHERE voided = 0 AND sold_at LIKE ?
    ''',
      [likeString],
    );
    return res.isNotEmpty ? res.first : {};
  }

  Future<Map<String, dynamic>?> getTopItemForMonth(int year, int month) async {
    final db = await database;
    final likeString = '$year-${month.toString().padLeft(2, '0')}-%';
    final res = await db.rawQuery(
      '''
      SELECT i.name, SUM(s.quantity_sold) as total_qty
      FROM sales s JOIN items i ON s.item_id = i.id
      WHERE s.voided = 0 AND s.sold_at LIKE ? GROUP BY s.item_id ORDER BY total_qty DESC LIMIT 1
    ''',
      [likeString],
    );
    return res.isNotEmpty ? res.first : null;
  }

  Future<List<Map<String, dynamic>>> getDailySalesForMonth(
    int year,
    int month,
  ) async {
    final db = await database;
    final likeString = '$year-${month.toString().padLeft(2, '0')}-%';
    return db.rawQuery(
      '''
      SELECT SUBSTR(sold_at, 9, 2) as day, SUM(total_price) as daily_total
      FROM sales WHERE voided = 0 AND sold_at LIKE ? GROUP BY day ORDER BY day ASC
    ''',
      [likeString],
    );
  }

  // ------------------------------------------------------------------
  // Customers / Utang ledger
  // ------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getAllCustomers() async {
    final db = await database;
    return db.query('customers', orderBy: 'name ASC');
  }

  Future<int> insertCustomer(Map<String, dynamic> customerMap) async {
    final db = await database;
    return db.insert('customers', customerMap);
  }

  Future<int> updateCustomer(Map<String, dynamic> customerMap) async {
    final db = await database;
    return db.update(
      'customers',
      customerMap,
      where: 'id = ?',
      whereArgs: [customerMap['id']],
    );
  }

  Future<int> deleteCustomer(String id) async {
    final db = await database;
    return db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getDebtLogsForCustomer(
    String customerId,
  ) async {
    final db = await database;
    return db.query(
      'debt_logs',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'date DESC',
    );
  }

  /// Records a charge or payment and atomically updates customer's total_debt.
  Future<void> recordDebtTransaction({
    required String customerId,
    required double amount,
    required String type, // 'charge' or 'payment'
    String? transactionId,
    String? note,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.insert('debt_logs', {
        'id': newId(),
        'customer_id': customerId,
        'transaction_id': transactionId,
        'amount': amount,
        'type': type,
        'date': now,
        'note': note,
      });
      final delta = type == 'payment' ? -amount : amount;
      await txn.execute(
        'UPDATE customers SET total_debt = MAX(0, total_debt + ?) WHERE id = ?',
        [delta, customerId],
      );
    });
  }

  // ------------------------------------------------------------------
  // Stock movements
  // ------------------------------------------------------------------

  Future<void> addStockMovement({
    required String itemId,
    required int qtyChange,
    double costPerUnit = 0.0,
    String? supplierName,
    required String reason,
  }) async {
    final db = await database;
    await db.insert('stock_movements', {
      'id': newId(),
      'item_id': itemId,
      'qty_change': qtyChange,
      'cost_per_unit': costPerUnit,
      'supplier_name': supplierName,
      'date': DateTime.now().toIso8601String(),
      'reason': reason,
    });
  }

  Future<void> recordStockMovement({
    required String itemId,
    required int qtyChange,
    double costPerUnit = 0.0,
    String? supplierName,
    required String reason,
  }) => addStockMovement(
    itemId: itemId,
    qtyChange: qtyChange,
    costPerUnit: costPerUnit,
    supplierName: supplierName,
    reason: reason,
  );

  /// Retrieves stock movement logs, optionally filtered by itemId.
  Future<List<Map<String, dynamic>>> getStockMovements({
    String? itemId,
    int limit = 100,
  }) async {
    final db = await database;
    if (itemId != null) {
      return db.query(
        'stock_movements',
        where: 'item_id = ?',
        whereArgs: [itemId],
        orderBy: 'date DESC',
        limit: limit,
      );
    }
    return db.query(
      'stock_movements',
      orderBy: 'date DESC',
      limit: limit,
    );
  }

  /// Retrieves stock movement logs joined with item names.
  Future<List<Map<String, dynamic>>> getStockMovementsWithDetails({
    String? itemId,
    int limit = 100,
  }) async {
    final db = await database;
    if (itemId != null) {
      return db.rawQuery('''
        SELECT sm.*, COALESCE(i.name, 'Unknown / Deleted Item') AS item_name
        FROM stock_movements sm
        LEFT JOIN items i ON sm.item_id = i.id
        WHERE sm.item_id = ?
        ORDER BY sm.date DESC
        LIMIT ?
      ''', [itemId, limit]);
    }
    return db.rawQuery('''
      SELECT sm.*, COALESCE(i.name, 'Unknown / Deleted Item') AS item_name
      FROM stock_movements sm
      LEFT JOIN items i ON sm.item_id = i.id
      ORDER BY sm.date DESC
      LIMIT ?
    ''', [limit]);
  }

  /// Atomically breaks down [boxCount] bulk units of [parentItemId] into [childItemId] pieces.
  Future<void> unpackTingiBox({
    required String parentItemId,
    required String childItemId,
    required int boxCount,
    required int piecesPerUnit,
    required String parentName,
    required String childName,
  }) async {
    final piecesProduced = boxCount * piecesPerUnit;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final parentCount = await txn.rawUpdate(
        'UPDATE items SET quantity = quantity - ?, updated_at = ? WHERE id = ? AND quantity >= ?',
        [boxCount, now, parentItemId, boxCount],
      );
      if (parentCount == 0) {
        throw StateError('Insufficient bulk stock to unpack');
      }

      await txn.rawUpdate(
        'UPDATE items SET quantity = quantity + ?, updated_at = ? WHERE id = ?',
        [piecesProduced, now, childItemId],
      );

      await txn.insert('stock_movements', {
        'id': newId(),
        'item_id': parentItemId,
        'qty_change': -boxCount,
        'cost_per_unit': 0.0,
        'supplier_name': null,
        'date': now,
        'reason': 'Tingi Unpack (Out to $childName)',
      });

      await txn.insert('stock_movements', {
        'id': newId(),
        'item_id': childItemId,
        'qty_change': piecesProduced,
        'cost_per_unit': 0.0,
        'supplier_name': null,
        'date': now,
        'reason': 'Tingi Unpack (In from $parentName)',
      });
    });
  }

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
