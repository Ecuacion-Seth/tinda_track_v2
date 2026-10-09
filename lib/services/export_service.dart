import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../db/database_helper.dart';
import '../models/item.dart';
import '../utils/csv.dart';

/// Builds CSV exports for inventory and sales, saved to a temp file and
/// handed to the Android share sheet (WhatsApp / Gmail / Drive / etc.).
class ExportService {
  final DatabaseHelper _db;

  ExportService(this._db);

  Future<XFile> buildInventoryCsv(
    List<Item> items, {
    Map<String, String>? categoryMap,
  }) async {
    Map<String, String> resolvedCategories = categoryMap ?? {};
    if (resolvedCategories.isEmpty) {
      try {
        final cats = await _db.getCategories();
        resolvedCategories = {
          for (final c in cats) c['id'] as String: c['name'] as String,
        };
      } catch (_) {}
    }

    final lines = <String>[
      csvRow([
        'Name',
        'Category',
        'Selling Price',
        'Cost Price',
        'Gross Profit/Unit',
        'Stock',
        'Low Stock Threshold',
        'Low Stock',
        'Barcode',
        'Expiration Date',
        'Last Updated',
      ]),
      for (final item in items)
        csvRow([
          item.name,
          resolvedCategories[item.categoryId] ?? item.categoryId,
          item.price.toStringAsFixed(2),
          item.costPrice.toStringAsFixed(2),
          item.profitPerUnit.toStringAsFixed(2),
          item.quantity,
          item.lowStockThreshold,
          item.isLowStock ? 'YES' : 'NO',
          item.barcode ?? '',
          item.expirationDate ?? '',
          item.updatedAt,
        ]),
    ];
    return _write('tindatrack_inventory.csv', lines);
  }


  Future<XFile> buildSalesCsv() async {
    final rows = await _db.getSalesForExport();
    final lines = <String>[
      csvRow([
        'Sold At',
        'Transaction ID',
        'Item',
        'Category',
        'Unit Price',
        'Quantity',
        'Total',
        'Voided',
      ]),
      for (final row in rows)
        csvRow([
          row['sold_at'],
          row['transaction_id'] ?? '',
          row['item_name'],
          row['category_name'] ?? '',
          row['unit_price'],
          row['quantity_sold'],
          row['total_price'],
          row['voided'] == 1 || row['voided'] == true ? 'YES' : 'NO',
        ]),
    ];
    return _write('tindatrack_sales.csv', lines);
  }

  Future<XFile> _write(String fileName, List<String> lines) async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/$fileName');
    await file.writeAsString('${lines.join('\n')}\n', flush: true);
    return XFile(file.path);
  }
}
