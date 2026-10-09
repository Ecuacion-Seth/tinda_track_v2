import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tinda_track_v2/db/database_helper.dart';
import 'package:tinda_track_v2/models/customer.dart';
import 'package:tinda_track_v2/providers/cart_provider.dart';
import 'package:tinda_track_v2/repositories/item_repository.dart';
import 'package:tinda_track_v2/repositories/sales_repository.dart';
import 'package:tinda_track_v2/utils/formatters.dart';
import 'package:tinda_track_v2/utils/validators.dart';

import 'test_support.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('TST-01: AppFormatters Edge Cases', () {
    test('peso formatting handles null, zero, negatives, and large numbers', () {
      expect(AppFormatters.peso(null), '₱0.00');
      expect(AppFormatters.peso(0), '₱0.00');
      expect(AppFormatters.peso(0.0), '₱0.00');
      expect(AppFormatters.peso(1234567.89), '₱1,234,567.89');
      expect(AppFormatters.peso(-50.5), '-₱50.50');
    });

    test('compactPeso handles extreme magnitudes', () {
      expect(AppFormatters.compactPeso(null), '₱0');
      expect(AppFormatters.compactPeso(0), '₱0');
      expect(AppFormatters.compactPeso(1500), '₱1.5K');
      expect(AppFormatters.compactPeso(2500000), '₱2.5M');
    });

    test('date and relative time handles nulls, corrupted strings, and edge dates', () {
      expect(AppFormatters.date(null), '');
      expect(AppFormatters.isoDate(null), '');
      expect(AppFormatters.isoDate(''), '');
      expect(AppFormatters.isoDate('not-a-date'), 'not-a-date');

      final date = DateTime(2026, 2, 28);
      expect(AppFormatters.date(date), 'Feb 28, 2026');

      final now = DateTime.now();
      expect(AppFormatters.timeAgo(null), '');
      expect(AppFormatters.timeAgo(now.add(const Duration(minutes: 5))), 'Just now');
      expect(AppFormatters.timeAgo(now.subtract(const Duration(seconds: 15))), 'Just now');
      expect(AppFormatters.timeAgo(now.subtract(const Duration(minutes: 42))), '42m ago');
      expect(AppFormatters.timeAgo(now.subtract(const Duration(hours: 5))), '5h ago');
      expect(AppFormatters.timeAgo(now.subtract(const Duration(days: 1, hours: 2))), 'Yesterday');
      expect(AppFormatters.timeAgo(now.subtract(const Duration(days: 4))), '4d ago');
    });
  });

  group('TST-01: AppValidators Corner Cases', () {
    test('required rejects null, empty, and whitespace-only strings', () {
      expect(AppValidators.required(null), isNotNull);
      expect(AppValidators.required(''), isNotNull);
      expect(AppValidators.required('   \t\n  '), isNotNull);
      expect(AppValidators.required('Valid text'), isNull);
    });

    test('positiveNumber rejects 0, negatives, letters, and accepts valid decimals', () {
      expect(AppValidators.positiveNumber(null), isNotNull);
      expect(AppValidators.positiveNumber(''), isNotNull);
      expect(AppValidators.positiveNumber('0'), isNotNull);
      expect(AppValidators.positiveNumber('0.00'), isNotNull);
      expect(AppValidators.positiveNumber('-15.5'), isNotNull);
      expect(AppValidators.positiveNumber('abc'), isNotNull);
      expect(AppValidators.positiveNumber('0.01'), isNull);
      expect(AppValidators.positiveNumber('999.99'), isNull);
    });

    test('nonNegativeNumber accepts zero and positive numbers, rejects negatives', () {
      expect(AppValidators.nonNegativeNumber('0'), isNull);
      expect(AppValidators.nonNegativeNumber('0.0'), isNull);
      expect(AppValidators.nonNegativeNumber('15.5'), isNull);
      expect(AppValidators.nonNegativeNumber('-1'), isNotNull);
      expect(AppValidators.nonNegativeNumber('-0.01'), isNotNull);
    });

    test('barcode allows optional empty string, enforces digits only and max 13 chars', () {
      expect(AppValidators.barcode(null), isNull);
      expect(AppValidators.barcode(''), isNull);
      expect(AppValidators.barcode('   '), isNull);
      expect(AppValidators.barcode('4800361397003'), isNull);
      expect(AppValidators.barcode('12345'), isNull);
      expect(AppValidators.barcode('48003613970031234'), isNotNull); // 17 digits (>13)
      expect(AppValidators.barcode('480036139A003'), isNotNull); // Letters
      expect(AppValidators.barcode('4800-361-397'), isNotNull); // Hyphens
    });

    test('phone validates Philippine 11-digit mobile format', () {
      expect(AppValidators.phone(null), isNull);
      expect(AppValidators.phone(''), isNull);
      expect(AppValidators.phone('09171234567'), isNull);
      expect(AppValidators.phone('0917 123 4567'), isNull);
      expect(AppValidators.phone('0917-123-4567'), isNull);
      expect(AppValidators.phone('+639171234567'), isNull);
      expect(AppValidators.phone('1234567'), isNotNull); // too short
      expect(AppValidators.phone('0281234567'), isNotNull); // landline
      expect(AppValidators.phone('0917123456789'), isNotNull); // too long
    });
  });

  group('TST-01: Financial Math & Discount Boundary Conditions', () {
    late Database db;
    late SalesRepository salesRepo;
    late ItemRepository itemRepo;
    late CartProvider cart;

    setUp(() async {
      db = await databaseFactory.openDatabase(inMemoryDatabasePath);
      DatabaseHelper.injectDatabase(db);
      itemRepo = ItemRepository(DatabaseHelper.instance);
      salesRepo = SalesRepository(DatabaseHelper.instance);
      cart = CartProvider(salesRepo);

      await db.execute('CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL)');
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
      await db.execute('CREATE INDEX idx_sales_transaction ON sales (transaction_id)');
      await db.execute('''
        CREATE TABLE stock_movements (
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
        CREATE TABLE customers (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          phone TEXT,
          total_debt REAL DEFAULT 0.0,
          created_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE debt_logs (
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
    });

    tearDown(() async {
      await db.close();
    });

    test('fixed discount greater than subtotal clamps total to 0.0 and never negative', () {
      final item = makeItem(id: 'i-test', price: 50.0, quantity: 10);
      cart.addItem(item, quantity: 1); // subtotal = 50.0

      cart.setDiscount(200.0); // Discount exceeds subtotal

      expect(cart.discountAmount, 50.0); // Clamped to subtotal
      expect(cart.total, 0.0); // Exactly 0.0, never negative
    });

    test('applying discounts to an empty cart remains 0.0 without crash', () {
      expect(cart.subtotal, 0.0);
      cart.applySeniorPwdDiscount();
      expect(cart.discountAmount, 0.0);
      expect(cart.total, 0.0);

      cart.applyPercentageDiscount(50.0);
      expect(cart.discountAmount, 0.0);
      expect(cart.total, 0.0);

      cart.setDiscount(100.0);
      expect(cart.discountAmount, 0.0);
      expect(cart.total, 0.0);
    });

    test('percentage discount values are safely clamped to [0.0, 100.0]', () {
      final item = makeItem(id: 'i-clamped', price: 100.0, quantity: 5);
      cart.addItem(item, quantity: 1);

      cart.applyPercentageDiscount(150.0); // Over 100%
      expect(cart.discountInfo.value, 100.0);
      expect(cart.discountAmount, 100.0);
      expect(cart.total, 0.0);

      cart.applyPercentageDiscount(-25.0); // Negative
      expect(cart.discountInfo.value, 0.0);
      expect(cart.discountAmount, 0.0);
      expect(cart.total, 100.0);
    });

    test('odd centavo remainder distribution across 3 items preserves exact totals', () async {
      // 3 items @ ₱10.00 each = ₱30.00 subtotal. Discount = ₱1.00 (₱0.33333... per item)
      final itemA = makeItem(id: 'item-1', name: 'Item 1', price: 10.0, quantity: 5);
      final itemB = makeItem(id: 'item-2', name: 'Item 2', price: 10.0, quantity: 5);
      final itemC = makeItem(id: 'item-3', name: 'Item 3', price: 10.0, quantity: 5);
      await itemRepo.insertItem(itemA);
      await itemRepo.insertItem(itemB);
      await itemRepo.insertItem(itemC);

      cart.addItem(itemA, quantity: 1);
      cart.addItem(itemB, quantity: 1);
      cart.addItem(itemC, quantity: 1);
      cart.setDiscount(1.0);

      expect(cart.total, 29.0);

      final success = await cart.checkout();
      expect(success, isTrue);

      final sales = await db.query('sales');
      expect(sales.length, 3);

      final totalCharged = sales.fold<double>(0.0, (sum, s) => sum + (s['total_price'] as num).toDouble());
      final totalDiscounts = sales.fold<double>(0.0, (sum, s) => sum + (s['discount_amount'] as num).toDouble());

      expect(totalCharged, closeTo(29.0, 0.001));
      expect(totalDiscounts, closeTo(1.0, 0.001));
    });

    test('customer credit overpayment records negative debt without corruption', () async {
      final customer = Customer(
        id: 'cust-1',
        name: 'Maria Santos',
        phone: '09171234567',
        totalDebt: 0.0,
        createdAt: '2026-08-26T00:00:00.000',
      );
      await itemRepo.insertCustomer(customer);

      // Charge ₱100
      await itemRepo.recordDebtTransaction(
        customerId: customer.id,
        amount: 100.0,
        type: 'charge',
        note: 'Store grocery purchase',
      );

      var updated = (await itemRepo.getAllCustomers()).first;
      expect(updated.totalDebt, 100.0);

      // Customer pays ₱150 (pays more than the ₱100 owed)
      await itemRepo.recordDebtTransaction(
        customerId: customer.id,
        amount: 150.0,
        type: 'payment',
        note: 'Paid with large bill',
      );

      updated = (await itemRepo.getAllCustomers()).first;
      expect(updated.totalDebt, 0.0); // Clamped at 0.0 debt, prevents invalid negative balance

      final logs = await itemRepo.getDebtLogs(customer.id);
      expect(logs.length, 2);
      expect(logs[0].type, DebtLogType.payment);
      expect(logs[0].amount, 150.0);
    });
  });
}
