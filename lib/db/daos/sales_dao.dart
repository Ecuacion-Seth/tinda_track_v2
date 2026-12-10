import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Data Access Object for sales, transactions, checkout, and sales analytics.
class SalesDao {
  final Future<Database> Function() _getDb;
  final _uuid = const Uuid();

  SalesDao(this._getDb);

  Future<Database> get _db => _getDb();

  String _newId() => _uuid.v4();

  /// Atomically decrements stock and records sales for each line. All rows
  /// of one checkout share a single transaction_id so they can be shown and
  /// voided as one receipt.
  ///
  /// Stock is decremented relative to the current row (`quantity - sold`),
  /// never written as an absolute value, so restocks or edits made after the
  /// item entered the cart are preserved. Only `itemMap['id']` is used.
  ///
  /// When [debtCustomerId] is given, the receipt's net total is charged to
  /// that customer's utang ledger inside the same database transaction.
  Future<String> processCheckout(
    List<({Map<String, dynamic> itemMap, Map<String, dynamic> saleMap})> ops, {
    String? debtCustomerId,
    String? debtNote,
  }) async {
    final db = await _db;
    final transactionId = _newId();
    await db.transaction((txn) async {
      var receiptTotal = 0.0;
      for (final op in ops) {
        op.saleMap['transaction_id'] = transactionId;
        receiptTotal += (op.saleMap['total_price'] as num?)?.toDouble() ?? 0.0;
        if (op.itemMap.isNotEmpty) {
          // Catalog item — decrement stock relative to the live row.
          final qtySold = (op.saleMap['quantity_sold'] as num?)?.toInt() ?? 0;
          final count = await txn.rawUpdate(
            'UPDATE items SET quantity = quantity - ?, updated_at = ? '
            'WHERE id = ? AND quantity >= ?',
            [
              qtySold,
              op.saleMap['sold_at'] ?? DateTime.now().toIso8601String(),
              op.itemMap['id'],
              qtySold,
            ],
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
            final costTotal =
                (op.saleMap['cost_total'] as num?)?.toDouble() ?? 0.0;
            await txn.insert('stock_movements', {
              'id': _newId(),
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

      if (debtCustomerId != null) {
        final updated = await txn.rawUpdate(
          'UPDATE customers SET total_debt = total_debt + ? WHERE id = ?',
          [receiptTotal, debtCustomerId],
        );
        if (updated == 0) {
          throw StateError('Customer $debtCustomerId not found');
        }
        await txn.insert('debt_logs', {
          'id': _newId(),
          'customer_id': debtCustomerId,
          'transaction_id': transactionId,
          'amount': receiptTotal,
          'type': 'charge',
          'date': DateTime.now().toIso8601String(),
          'note': debtNote,
        });
      }
    });
    return transactionId;
  }

  Future<List<Map<String, dynamic>>> getTransactions({int limit = 100}) async {
    final db = await _db;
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
    final db = await _db;
    return db.rawQuery(
      '''
      SELECT s.item_id, s.quantity_sold, s.total_price,
             COALESCE(i.name, s.quick_label, 'Deleted item') AS name
      FROM sales s
      LEFT JOIN items i ON i.id = s.item_id
      WHERE s.transaction_id = ? AND s.voided = 0
      ORDER BY s.rowid ASC
    ''',
      [transactionId],
    );
  }

  /// Soft-voids a receipt: flags its lines, restores item stock, and reverses
  /// any utang charged for it.
  /// Returns the number of sale lines affected (0 if unknown id).
  Future<int> voidTransaction(String transactionId) async {
    final db = await _db;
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
          'id': _newId(),
          'item_id': entry.key,
          'qty_change': entry.value,
          'cost_per_unit': 0.0,
          'supplier_name': null,
          'date': DateTime.now().toIso8601String(),
          'reason': 'Sale Void Restore',
        });
      }

      // Reverse any utang charged for this receipt. Logged as a 'payment'
      // entry so the ledger shows it as a credit and the history stays intact.
      final charges = await txn.query(
        'debt_logs',
        columns: ['customer_id', 'amount'],
        where: "transaction_id = ? AND type = 'charge'",
        whereArgs: [transactionId],
      );
      for (final charge in charges) {
        final customerId = charge['customer_id'] as String;
        final amount = (charge['amount'] as num?)?.toDouble() ?? 0.0;
        if (amount <= 0) continue;
        await txn.insert('debt_logs', {
          'id': _newId(),
          'customer_id': customerId,
          'transaction_id': transactionId,
          'amount': amount,
          'type': 'payment',
          'date': DateTime.now().toIso8601String(),
          'note': 'Sale voided (utang reversed)',
        });
        await txn.execute(
          'UPDATE customers SET total_debt = MAX(0, total_debt - ?) WHERE id = ?',
          [amount, customerId],
        );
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
    final db = await _db;
    return db.rawQuery('''
      SELECT s.sold_at, s.transaction_id,
             COALESCE(i.name, s.quick_label, 'Quick Item') AS item_name,
             c.name AS category_name, i.price AS unit_price,
             s.quantity_sold, s.total_price, s.voided
      FROM sales s
      LEFT JOIN items i ON i.id = s.item_id
      LEFT JOIN categories c ON c.id = i.category_id
      ORDER BY s.sold_at ASC
    ''');
  }

  Future<double> getTodaysRevenue() async {
    final db = await _db;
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
    final db = await _db;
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
    final db = await _db;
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
    final db = await _db;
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
    final db = await _db;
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
    final db = await _db;
    int nextMonth = month == 12 ? 1 : month + 1;
    return db.query(
      'seasonal_recommendations',
      where: 'month IN (?, ?)',
      whereArgs: [month, nextMonth],
    );
  }

  Future<Map<String, dynamic>> getMonthlySalesSummary(
    int year,
    int month,
  ) async {
    final db = await _db;
    final likeString = '$year-${month.toString().padLeft(2, '0')}-%';
    final res = await db.rawQuery(
      '''
      SELECT SUM(total_price) as revenue,
             SUM(COALESCE(cost_total, 0)) as cogs,
             SUM(quantity_sold) as units,
             -- Receipts, not lines. Legacy rows without a transaction_id
             -- each count as their own receipt.
             COUNT(DISTINCT COALESCE(transaction_id, id)) as trans_count
      FROM sales WHERE voided = 0 AND sold_at LIKE ?
    ''',
      [likeString],
    );
    return res.isNotEmpty ? res.first : {};
  }

  Future<Map<String, dynamic>?> getTopItemForMonth(int year, int month) async {
    final db = await _db;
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
    final db = await _db;
    final likeString = '$year-${month.toString().padLeft(2, '0')}-%';
    return db.rawQuery(
      '''
      SELECT SUBSTR(sold_at, 9, 2) as day, SUM(total_price) as daily_total
      FROM sales WHERE voided = 0 AND sold_at LIKE ? GROUP BY day ORDER BY day ASC
    ''',
      [likeString],
    );
  }
}
