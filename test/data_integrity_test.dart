import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tinda_track_v2/db/database_helper.dart';
import 'package:tinda_track_v2/models/customer.dart';
import 'package:tinda_track_v2/providers/cart_provider.dart';
import 'package:tinda_track_v2/providers/inventory_provider.dart';
import 'package:tinda_track_v2/repositories/item_repository.dart';
import 'package:tinda_track_v2/repositories/sales_repository.dart';

import 'test_support.dart';

/// Regression tests for stale-write and utang consistency defects.
void main() {
  late Database db;
  late ItemRepository itemRepo;
  late SalesRepository salesRepo;
  late CartProvider cart;

  const itemId = 'integrity-item';
  const customerId = 'integrity-cust';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    DatabaseHelper.injectDatabase(db);
    await DatabaseHelper.instance.createSchema(db);
    itemRepo = ItemRepository(DatabaseHelper.instance);
    salesRepo = SalesRepository(DatabaseHelper.instance);
    cart = CartProvider(salesRepo);

    await itemRepo.insertItem(
      makeItem(id: itemId, name: 'Integrity Coke', price: 20, quantity: 10,
          barcode: 'INTEGRITY-1'),
    );
    await itemRepo.insertCustomer(
      Customer(
        id: customerId,
        name: 'Aling Nena',
        phone: '',
        totalDebt: 0.0,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<int> stockOf(String id) async =>
      (await itemRepo.getItemById(id))!.quantity;

  Future<double> debtOf(String id) async =>
      (await itemRepo.getAllCustomers()).firstWhere((c) => c.id == id).totalDebt;

  group('Checkout uses live stock, not the cart snapshot', () {
    test('restock made after adding to cart is preserved', () async {
      final snapshot = (await itemRepo.getItemById(itemId))!; // qty 10
      cart.addItem(snapshot);

      await itemRepo.restockItem(itemId: itemId, addedQty: 20); // DB = 30
      expect(await cart.checkout(), isTrue);

      expect(await stockOf(itemId), 29);
    });

    test('price edit made after adding to cart is not reverted', () async {
      final snapshot = (await itemRepo.getItemById(itemId))!;
      cart.addItem(snapshot);

      await itemRepo.updateItem(snapshot.copyWith(price: 25.0));
      expect(await cart.checkout(), isTrue);

      final after = (await itemRepo.getItemById(itemId))!;
      expect(after.price, 25.0);
      expect(after.quantity, 9);
    });
  });

  group('Restock', () {
    test('works for items outside the loaded page and logs a movement',
        () async {
      final inventory = InventoryProvider(itemRepo);
      // No refresh(): the item is not in the provider's cache at all.
      final newQty = await inventory.restock(itemId, 5, reason: 'Test');

      expect(newQty, 15);
      expect(await stockOf(itemId), 15);
      final moves = await itemRepo.getStockMovements(itemId: itemId);
      expect(moves.single['qty_change'], 5);
      expect(moves.single['reason'], 'Test');
    });

    test('adds relative to live stock after a sale', () async {
      final inventory = InventoryProvider(itemRepo);
      await inventory.refresh(); // cache holds qty 10

      cart.addItem((await itemRepo.getItemById(itemId))!, quantity: 3);
      expect(await cart.checkout(), isTrue); // DB = 7

      expect(await inventory.restock(itemId, 5), 12);
      expect(await stockOf(itemId), 12);
    });

    test('unknown item fails without logging a movement', () async {
      final inventory = InventoryProvider(itemRepo);
      expect(await inventory.restock('no-such-item', 5), isNull);
      expect(inventory.error, isNotNull);
      expect(await itemRepo.getStockMovements(itemId: 'no-such-item'), isEmpty);
    });
  });

  group('Utang checkout and void', () {
    test('charge is recorded atomically with the sale', () async {
      cart.addItem((await itemRepo.getItemById(itemId))!, quantity: 2);
      expect(await cart.checkout(utangCustomerId: customerId), isTrue);

      expect(await debtOf(customerId), 40.0);
      final logs = await itemRepo.getDebtLogs(customerId);
      expect(logs.single.type, DebtLogType.charge);
      expect(logs.single.transactionId, cart.lastTransactionId);
    });

    test('charge honours the cart discount', () async {
      cart.addItem((await itemRepo.getItemById(itemId))!, quantity: 5); // 100
      cart.applyFixedDiscount(10);
      expect(await cart.checkout(utangCustomerId: customerId), isTrue);

      expect(await debtOf(customerId), closeTo(90.0, 0.001));
    });

    test('unknown customer rolls back the whole sale', () async {
      final before = (await salesRepo.getTransactions(limit: 100000)).length;
      cart.addItem((await itemRepo.getItemById(itemId))!, quantity: 2);
      expect(await cart.checkout(utangCustomerId: 'ghost'), isFalse);

      expect(cart.status, CheckoutStatus.failure);
      expect(await stockOf(itemId), 10);
      final after = (await salesRepo.getTransactions(limit: 100000)).length;
      expect(after, before);
    });

    test('voiding an utang sale reverses the debt once', () async {
      cart.addItem((await itemRepo.getItemById(itemId))!, quantity: 2);
      expect(await cart.checkout(utangCustomerId: customerId), isTrue);
      final txId = cart.lastTransactionId!;

      expect(await salesRepo.voidTransaction(txId), isTrue);
      expect(await debtOf(customerId), 0.0);
      expect(await stockOf(itemId), 10);

      final logs = await itemRepo.getDebtLogs(customerId);
      expect(logs.length, 2);
      expect(logs.where((l) => l.type == DebtLogType.payment).length, 1);

      // A second void is a no-op and must not credit the customer again.
      expect(await salesRepo.voidTransaction(txId), isFalse);
      expect((await itemRepo.getDebtLogs(customerId)).length, 2);
    });

    test('voiding a cash sale leaves customer debt untouched', () async {
      await itemRepo.recordDebtTransaction(
        customerId: customerId,
        amount: 50,
        type: 'charge',
      );
      cart.addItem((await itemRepo.getItemById(itemId))!);
      expect(await cart.checkout(), isTrue);

      expect(await salesRepo.voidTransaction(cart.lastTransactionId!), isTrue);
      expect(await debtOf(customerId), 50.0);
    });
  });

  group('Reports and history', () {
    test('monthly transactions count receipts, not lines', () async {
      final now = DateTime.now();
      final before =
          (await salesRepo.getMonthlySummary(now.year, now.month)).transactions;

      // One receipt with two lines (catalog item + quick item).
      cart.addItem((await itemRepo.getItemById(itemId))!);
      cart.addQuickItem(label: 'Ice Candy', price: 5);
      expect(await cart.checkout(), isTrue);

      final after =
          (await salesRepo.getMonthlySummary(now.year, now.month)).transactions;
      expect(after - before, 1);
    });

    test('seeded demo sales appear in sales history', () async {
      final history = await salesRepo.getTransactions(limit: 5);
      expect(history, isNotEmpty);
    });
  });

  group('Customers', () {
    test('cannot delete a customer who still owes money', () async {
      await itemRepo.recordDebtTransaction(
        customerId: customerId,
        amount: 30,
        type: 'charge',
      );
      expect(
        () => itemRepo.deleteCustomer(customerId),
        throwsA(isA<StateError>()),
      );
      expect(await debtOf(customerId), 30.0);
    });
  });
}
