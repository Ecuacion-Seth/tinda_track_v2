import 'package:sqflite/sqflite.dart';

/// Data Access Object for item catalogue and category operations.
class ItemDao {
  final Future<Database> Function() _getDb;

  ItemDao(this._getDb);

  Future<Database> get _db => _getDb();

  Future<List<Map<String, dynamic>>> getAllItems() async {
    final db = await _db;
    return db.query('items', orderBy: 'name ASC');
  }

  Future<List<Map<String, dynamic>>> getItemsPaged({
    int limit = 50,
    int offset = 0,
    String? categoryId,
    String? query,
  }) async {
    final db = await _db;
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

    final whereString =
        whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null;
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
    final db = await _db;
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

    final whereString =
        whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as total FROM items${whereString != null ? ' WHERE $whereString' : ''}',
      whereArgs.isNotEmpty ? whereArgs : null,
    );
    return (result.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<int> insertItem(Map<String, dynamic> itemMap) async {
    final db = await _db;
    return db.insert('items', itemMap);
  }

  Future<int> updateItem(Map<String, dynamic> itemMap) async {
    final db = await _db;
    return db.update(
      'items',
      itemMap,
      where: 'id = ?',
      whereArgs: [itemMap['id']],
    );
  }

  Future<int> deleteItem(String id) async {
    final db = await _db;
    return db.delete('items', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, dynamic>?> getItemByBarcode(String barcode) async {
    final db = await _db;
    final result = await db.query(
      'items',
      where: 'barcode = ?',
      whereArgs: [barcode],
      limit: 1,
    );
    return result.isNotEmpty ? result.first : null;
  }

  Future<Map<String, dynamic>?> getItemById(String id) async {
    final db = await _db;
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
    final db = await _db;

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
    final db = await _db;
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

  Future<List<Map<String, dynamic>>> getCategories() async {
    final db = await _db;
    return db.query('categories', orderBy: 'name ASC');
  }

  Future<int> getTotalItemsCount() async {
    final db = await _db;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) as count FROM items'),
        ) ??
        0;
  }

  Future<int> getLowStockCount() async {
    final db = await _db;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) as count FROM items WHERE quantity <= low_stock_threshold',
          ),
        ) ??
        0;
  }

  Future<int> getExpiringItemCount({int daysAhead = 7}) async {
    final db = await _db;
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
}
