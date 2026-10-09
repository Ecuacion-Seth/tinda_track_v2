import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tinda_track_v2/db/database_helper.dart';
import 'package:tinda_track_v2/models/item.dart';
import 'package:tinda_track_v2/providers/cart_provider.dart';
import 'package:tinda_track_v2/providers/theme_provider.dart';
import 'package:tinda_track_v2/repositories/item_repository.dart';
import 'package:tinda_track_v2/repositories/sales_repository.dart';
import 'package:tinda_track_v2/services/receipt_printer_service.dart';

import 'test_support.dart';

void main() {
  late Database db;
  late ItemRepository itemRepo;
  late SalesRepository salesRepo;
  late CartProvider cart;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    DatabaseHelper.injectDatabase(db);
    itemRepo = ItemRepository(DatabaseHelper.instance);
    salesRepo = SalesRepository(DatabaseHelper.instance);
    cart = CartProvider(salesRepo);

    // Schema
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
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  });

  tearDown(() async {
    await db.close();
  });

  group('BIZ-01: Tingi / Packaging Breakdown Engine', () {
    test('unpackTingiBox transfers stock atomically and logs movements', () async {
      final parentBox = makeItem(
        id: 'box-1',
        name: 'Lucky Me Pancit Canton Box (72s)',
        quantity: 5,
      );
      final retailPiece = Item(
        id: 'piece-1',
        name: 'Lucky Me Pancit Canton Original',
        categoryId: 'cat_drinks',
        price: 18.0,
        quantity: 10,
        parentItemId: 'box-1',
        piecesPerUnit: 72,
        updatedAt: '2026-08-26T00:00:00.000',
      );

      await itemRepo.insertItem(parentBox);
      await itemRepo.insertItem(retailPiece);

      // Unpack 2 boxes -> should remove 2 boxes and add 144 pieces (72 * 2)
      await itemRepo.unpackTingiBox(
        parentItem: parentBox,
        childItem: retailPiece,
        boxCount: 2,
      );

      final updatedParent = await itemRepo.getItemById('box-1');
      final updatedChild = await itemRepo.getItemById('piece-1');

      expect(updatedParent!.quantity, 3); // 5 - 2
      expect(updatedChild!.quantity, 154); // 10 + 144

      // Verify audit logs
      final logs = await itemRepo.getStockMovementsWithDetails();
      expect(logs.length, 2);

      final boxLog = logs.firstWhere((l) => l['item_id'] == 'box-1');
      expect(boxLog['qty_change'], -2);
      expect((boxLog['reason'] as String).contains('Tingi Unpack'), isTrue);

      final pieceLog = logs.firstWhere((l) => l['item_id'] == 'piece-1');
      expect(pieceLog['qty_change'], 144);
      expect((pieceLog['reason'] as String).contains('Tingi Unpack'), isTrue);
    });

    test('unpackTingiBox throws when parent stock is insufficient', () async {
      final parentBox = makeItem(id: 'box-2', quantity: 1);
      final retailPiece = Item(
        id: 'piece-2',
        name: 'Retail Item',
        categoryId: 'cat_drinks',
        price: 10.0,
        quantity: 0,
        parentItemId: 'box-2',
        piecesPerUnit: 24,
        updatedAt: '2026-08-26T00:00:00.000',
      );

      await itemRepo.insertItem(parentBox);
      await itemRepo.insertItem(retailPiece);

      expect(
        () => itemRepo.unpackTingiBox(
          parentItem: parentBox,
          childItem: retailPiece,
          boxCount: 5, // Exceeds available stock
        ),
        throwsStateError,
      );
    });
  });

  group('BIZ-02: Discounts & Promotions Engine', () {
    test('applySeniorPwdDiscount computes statutory 20% markdown', () async {
      final item1 = makeItem(id: 'i-1', price: 100.0, quantity: 10);
      cart.addItem(item1, quantity: 2); // Subtotal = 200.0

      expect(cart.subtotal, 200.0);
      expect(cart.total, 200.0);

      cart.applySeniorPwdDiscount();

      expect(cart.discountInfo.type, CartDiscountType.seniorPwd);
      expect(cart.discountAmount, 40.0); // 20% of 200.0
      expect(cart.total, 160.0); // 200.0 - 40.0
    });

    test('applyPercentageDiscount applies custom rate and recalculates on quantity change', () async {
      final item = makeItem(id: 'i-2', price: 50.0, quantity: 10);
      cart.addItem(item, quantity: 2); // 100.0

      cart.applyPercentageDiscount(10.0); // 10%
      expect(cart.discountAmount, 10.0);
      expect(cart.total, 90.0);

      // Add one more item
      cart.addItem(item, quantity: 1); // Subtotal = 150.0
      expect(cart.subtotal, 150.0);
      expect(cart.discountAmount, 15.0); // 10% of 150.0
      expect(cart.total, 135.0);
    });

    test('checkout distributes total discount proportionally across sales records', () async {
      final itemA = makeItem(id: 'item-a', name: 'Item A', price: 100.0, quantity: 5);
      final itemB = makeItem(id: 'item-b', name: 'Item B', price: 300.0, quantity: 5);
      await itemRepo.insertItem(itemA);
      await itemRepo.insertItem(itemB);

      cart.addItem(itemA, quantity: 1); // 100
      cart.addItem(itemB, quantity: 1); // 300 -> Total gross = 400

      cart.setDiscount(40.0); // 10% overall
      expect(cart.total, 360.0);

      final success = await cart.checkout();
      expect(success, isTrue);

      final sales = await db.query('sales', orderBy: 'total_price ASC');
      expect(sales.length, 2);

      // itemA is 100/400 (25%) -> discount = 10.0, net = 90.0
      expect(sales[0]['item_id'], 'item-a');
      expect((sales[0]['discount_amount'] as num).toDouble(), closeTo(10.0, 0.01));
      expect((sales[0]['total_price'] as num).toDouble(), closeTo(90.0, 0.01));

      // itemB is 300/400 (75%) -> discount = 30.0, net = 270.0
      expect(sales[1]['item_id'], 'item-b');
      expect((sales[1]['discount_amount'] as num).toDouble(), closeTo(30.0, 0.01));
      expect((sales[1]['total_price'] as num).toDouble(), closeTo(270.0, 0.01));
    });
  });

  group('BIZ-04: Receipt Printing & ESC/POS Generation', () {
    test('buildReceiptText builds formatted multi-column receipt', () {
      final receipt = ReceiptPrinterService.buildReceiptText(
        transactionId: 'TX-123456789012',
        items: const [
          ReceiptLine(name: 'Piattos Cheese', quantity: 2, unitPrice: 18.0, totalPrice: 36.0),
          ReceiptLine(name: 'Coke Swakto', quantity: 1, unitPrice: 15.0, totalPrice: 15.0),
        ],
        subtotal: 51.0,
        discountAmount: 10.2,
        discountLabel: 'Senior Citizen (20%)',
        total: 40.8,
        cashReceived: 50.0,
        change: 9.2,
      );

      expect(receipt.contains('TINDATRACK POS'), isTrue);
      expect(receipt.contains('Piattos Cheese'), isTrue);
      expect(receipt.contains('Coke Swakto'), isTrue);
      expect(receipt.contains('Senior Citizen (20%)'), isTrue);
      expect(receipt.contains('TOTAL DUE:'), isTrue);
      expect(receipt.contains('Maraming Salamat Po!'), isTrue);
    });

    test('buildEscPosBytes generates binary command bytes with initialization and cut', () {
      final bytes = ReceiptPrinterService.buildEscPosBytes(
        transactionId: 'TX-TEST-BYTE',
        items: const [
          ReceiptLine(name: 'Sprite Can', quantity: 1, unitPrice: 35.0, totalPrice: 35.0),
        ],
        subtotal: 35.0,
        discountAmount: 0.0,
        total: 35.0,
      );

      expect(bytes.isNotEmpty, isTrue);
      // ESC @ initialize command: 0x1B, 0x40
      expect(bytes[0], 0x1B);
      expect(bytes[1], 0x40);
      // Ends with feed (0x1B, 0x64, 0x03) and cut command: 0x1D, 0x56, 0x01
      expect(bytes[bytes.length - 3], 0x1D);
      expect(bytes[bytes.length - 2], 0x56);
      expect(bytes[bytes.length - 1], 0x01);
    });
  });

  group('UI-04: Theme Persistence in SQLite Settings', () {
    test('ThemeProvider loads, updates and persists themeMode across restarts', () async {
      final themeProvider = ThemeProvider();
      await themeProvider.loadTheme();
      expect(themeProvider.themeMode, ThemeMode.system);

      await themeProvider.setThemeMode(ThemeMode.dark);
      expect(themeProvider.themeMode, ThemeMode.dark);

      // Verify written to app_settings table
      final savedValue = await DatabaseHelper.instance.getSetting('theme_mode');
      expect(savedValue, 'dark');

      // Verify reading via a second provider
      final secondProvider = ThemeProvider();
      await secondProvider.loadTheme();
      expect(secondProvider.themeMode, ThemeMode.dark);
    });
  });
}
