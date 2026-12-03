import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Data Access Object for stock movements, restock audit trails, and Tingi box unpackings.
class StockMovementDao {
  final Future<Database> Function() _getDb;
  final _uuid = const Uuid();

  StockMovementDao(this._getDb);

  Future<Database> get _db => _getDb();

  String _newId() => _uuid.v4();

  Future<void> addStockMovement({
    required String itemId,
    required int qtyChange,
    double costPerUnit = 0.0,
    String? supplierName,
    required String reason,
  }) async {
    final db = await _db;
    await db.insert('stock_movements', {
      'id': _newId(),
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
  }) =>
      addStockMovement(
        itemId: itemId,
        qtyChange: qtyChange,
        costPerUnit: costPerUnit,
        supplierName: supplierName,
        reason: reason,
      );

  /// Atomically adds [addedQty] to an item's live stock and logs the movement.
  /// Uses `quantity = quantity + ?` so concurrent sales are never overwritten.
  /// [costPerUnit] defaults to the item's current cost price. Returns the new
  /// quantity; throws [StateError] if the item does not exist.
  Future<int> restockItem({
    required String itemId,
    required int addedQty,
    double? costPerUnit,
    String? supplierName,
    String reason = 'Restock',
  }) async {
    if (addedQty <= 0) {
      throw ArgumentError.value(addedQty, 'addedQty', 'must be positive');
    }
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    return db.transaction((txn) async {
      final updated = await txn.rawUpdate(
        'UPDATE items SET quantity = quantity + ?, updated_at = ? WHERE id = ?',
        [addedQty, now, itemId],
      );
      if (updated == 0) {
        throw StateError('Item $itemId not found');
      }
      final row = (await txn.query(
        'items',
        columns: ['quantity', 'cost_price'],
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      ))
          .first;
      await txn.insert('stock_movements', {
        'id': _newId(),
        'item_id': itemId,
        'qty_change': addedQty,
        'cost_per_unit':
            costPerUnit ?? (row['cost_price'] as num?)?.toDouble() ?? 0.0,
        'supplier_name': supplierName,
        'date': now,
        'reason': reason,
      });
      return (row['quantity'] as num).toInt();
    });
  }

  /// Retrieves stock movement logs, optionally filtered by itemId.
  Future<List<Map<String, dynamic>>> getStockMovements({
    String? itemId,
    int limit = 100,
  }) async {
    final db = await _db;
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
    final db = await _db;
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
    final db = await _db;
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
        'id': _newId(),
        'item_id': parentItemId,
        'qty_change': -boxCount,
        'cost_per_unit': 0.0,
        'supplier_name': null,
        'date': now,
        'reason': 'Tingi Unpack (Out to $childName)',
      });

      await txn.insert('stock_movements', {
        'id': _newId(),
        'item_id': childItemId,
        'qty_change': piecesProduced,
        'cost_per_unit': 0.0,
        'supplier_name': null,
        'date': now,
        'reason': 'Tingi Unpack (In from $parentName)',
      });
    });
  }
}
