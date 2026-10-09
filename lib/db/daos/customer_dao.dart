import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Data Access Object for customer accounts and debt (utang) transactions.
class CustomerDao {
  final Future<Database> Function() _getDb;
  final _uuid = const Uuid();

  CustomerDao(this._getDb);

  Future<Database> get _db => _getDb();

  String _newId() => _uuid.v4();

  Future<List<Map<String, dynamic>>> getAllCustomers() async {
    final db = await _db;
    return db.query('customers', orderBy: 'name ASC');
  }

  Future<int> insertCustomer(Map<String, dynamic> customerMap) async {
    final db = await _db;
    return db.insert('customers', customerMap);
  }

  Future<int> updateCustomer(Map<String, dynamic> customerMap) async {
    final db = await _db;
    return db.update(
      'customers',
      customerMap,
      where: 'id = ?',
      whereArgs: [customerMap['id']],
    );
  }

  Future<int> deleteCustomer(String id) async {
    final db = await _db;
    return db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getDebtLogsForCustomer(
    String customerId,
  ) async {
    final db = await _db;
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
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.insert('debt_logs', {
        'id': _newId(),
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
}
