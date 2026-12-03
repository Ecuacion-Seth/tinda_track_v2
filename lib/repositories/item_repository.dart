import '../db/database_helper.dart';
import '../models/category.dart';
import '../models/customer.dart';
import '../models/item.dart';


class ItemRepository {
  final DatabaseHelper _db;

  ItemRepository(this._db);

  Future<List<Item>> getAllItems() async {
    final rows = await _db.getAllItems();
    return rows.map(Item.fromMap).toList();
  }

  Future<List<Item>> getItemsPaged({
    int limit = 50,
    int offset = 0,
    String? categoryId,
    String? query,
  }) async {
    final rows = await _db.getItemsPaged(
      limit: limit,
      offset: offset,
      categoryId: categoryId,
      query: query,
    );
    return rows.map(Item.fromMap).toList();
  }

  Future<int> getItemsCount({String? categoryId, String? query}) =>
      _db.getItemsCount(categoryId: categoryId, query: query);

  Future<List<Item>> getExpiringItems({int daysAhead = 7}) async {
    final rows = await _db.getExpiringItems(daysAhead: daysAhead);
    return rows.map(Item.fromMap).toList();
  }

  Future<List<Category>> getCategories() async {
    final rows = await _db.getCategories();
    return rows.map(Category.fromMap).toList();
  }


  Future<void> insertItem(Item item) => _db.insertItem(item.toMap());

  Future<void> updateItem(Item item) => _db.updateItem(item.toMap());

  Future<void> deleteItem(String id) => _db.deleteItem(id);

  Future<Item?> getItemByBarcode(String barcode) async {
    final row = await _db.getItemByBarcode(barcode);
    return row == null ? null : Item.fromMap(row);
  }

  Future<Item?> getItemById(String id) async {
    final row = await _db.getItemById(id);
    return row == null ? null : Item.fromMap(row);
  }

  Future<List<Item>> searchItemsByKeywords(List<String> keywords) async {
    final rows = await _db.searchItemsByKeywords(keywords);
    return rows.map(Item.fromMap).toList();
  }

  // ------------------------------------------------------------------
  // Customer / Utang ledger
  // ------------------------------------------------------------------

  Future<List<Customer>> getAllCustomers() async {
    final rows = await _db.getAllCustomers();
    return rows.map(Customer.fromMap).toList();
  }

  Future<void> insertCustomer(Customer customer) =>
      _db.insertCustomer(customer.toMap());

  Future<void> updateCustomer(Customer customer) =>
      _db.updateCustomer(customer.toMap());

  Future<void> deleteCustomer(String id) => _db.deleteCustomer(id);

  Future<List<DebtLog>> getDebtLogs(String customerId) async {
    final rows = await _db.getDebtLogsForCustomer(customerId);
    return rows.map(DebtLog.fromMap).toList();
  }

  Future<void> recordDebtTransaction({
    required String customerId,
    required double amount,
    required String type,
    String? transactionId,
    String? note,
  }) => _db.recordDebtTransaction(
    customerId: customerId,
    amount: amount,
    type: type,
    transactionId: transactionId,
    note: note,
  );

  // ------------------------------------------------------------------
  // Stock Movements
  // ------------------------------------------------------------------

  Future<void> recordStockMovement({
    required String itemId,
    required int qtyChange,
    double costPerUnit = 0.0,
    String? supplierName,
    required String reason,
  }) => _db.recordStockMovement(
    itemId: itemId,
    qtyChange: qtyChange,
    costPerUnit: costPerUnit,
    supplierName: supplierName,
    reason: reason,
  );

  /// Atomically adds stock and logs the movement. Returns the new quantity.
  Future<int> restockItem({
    required String itemId,
    required int addedQty,
    double? costPerUnit,
    String? supplierName,
    String reason = 'Restock',
  }) => _db.restockItem(
    itemId: itemId,
    addedQty: addedQty,
    costPerUnit: costPerUnit,
    supplierName: supplierName,
    reason: reason,
  );

  Future<List<Map<String, dynamic>>> getStockMovements({
    String? itemId,
    int limit = 100,
  }) => _db.getStockMovements(itemId: itemId, limit: limit);

  Future<List<Map<String, dynamic>>> getStockMovementsWithDetails({
    String? itemId,
    int limit = 100,
  }) => _db.getStockMovementsWithDetails(itemId: itemId, limit: limit);

  Future<void> unpackTingiBox({
    required Item parentItem,
    required Item childItem,
    int boxCount = 1,
  }) => _db.unpackTingiBox(
    parentItemId: parentItem.id,
    childItemId: childItem.id,
    boxCount: boxCount,
    piecesPerUnit: childItem.piecesPerUnit,
    parentName: parentItem.name,
    childName: childItem.name,
  );
}
