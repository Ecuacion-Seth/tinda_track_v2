import '../db/database_helper.dart';
import '../models/transaction.dart';
import '../models/item.dart';
import '../models/seasonal_recommendation.dart';
import '../models/summary_models.dart';

class SalesRepository {
  final DatabaseHelper _db;

  SalesRepository(this._db);

  /// Atomically decrements stock and records sales for each line.
  /// Supports both catalog items (Item != null) and quick ad-hoc entries.
  /// When [debtCustomerId] is set, the receipt total is charged to that
  /// customer's utang in the same database transaction.
  Future<String> processCheckout(
    List<({Item? item, String? quickLabel, double unitPrice, double unitCost, int quantitySold})> lines, {
    double totalDiscount = 0.0,
    String? debtCustomerId,
    String? debtNote,
  }) async {
    final now = DateTime.now().toIso8601String();
    final grossTotal = lines.fold<double>(
      0.0,
      (sum, l) => sum + (l.unitPrice * l.quantitySold),
    );

    final ops =
        lines.map((line) {
          // Only the id is passed: the DAO decrements stock against the live
          // row, so the cart's cached Item can't overwrite newer data.
          // Ad-hoc quick items have no stock to decrement.
          final Map<String, dynamic> itemMap =
              line.item != null ? {'id': line.item!.id} : {};
          final lineGross = line.unitPrice * line.quantitySold;
          final lineDiscount = (grossTotal > 0 && totalDiscount > 0)
              ? (lineGross / grossTotal) * totalDiscount
              : 0.0;
          final lineNet = (lineGross - lineDiscount).clamp(0.0, double.infinity);

          return (
            itemMap: itemMap,
            saleMap: <String, dynamic>{
              'id': _db.newId(),
              'item_id': line.item?.id, // null for quick items
              'quick_label': line.quickLabel,
              'quantity_sold': line.quantitySold,
              'total_price': lineNet,
              'cost_total': line.unitCost * line.quantitySold,
              'discount_amount': lineDiscount,
              'sold_at': now,
            },
          );
        }).toList();
    return _db.processCheckout(
      ops,
      debtCustomerId: debtCustomerId,
      debtNote: debtNote,
    );
  }

  Future<DashboardStats> getDashboardStats() async {
    final totalItems = await _db.getTotalItemsCount();
    final lowStockCount = await _db.getLowStockCount();
    final todaysRevenue = await _db.getTodaysRevenue();
    final todaysProfit = await _db.getTodaysProfit();
    final expiringCount = await _db.getExpiringItemCount();
    return DashboardStats(
      totalItems: totalItems,
      lowStockCount: lowStockCount,
      todaysRevenue: todaysRevenue,
      todaysProfit: todaysProfit,
      expiringItemCount: expiringCount,
    );
  }

  Future<List<DailySalePoint>> getDailySalesLast7Days() async {
    final rows = await _db.getSalesLast7Days();
    final points = <DailySalePoint>[];
    for (final row in rows) {
      final day = DateTime.tryParse(row['sold_at'] as String? ?? '');
      if (day == null) continue;
      points.add(
        DailySalePoint(
          day: DateTime(day.year, day.month, day.day),
          total:
              (row['daily_total'] as num?)?.toDouble() ??
              (row['total_price'] as num?)?.toDouble() ??
              0.0,
        ),
      );
    }
    return points;
  }

  Future<List<ItemVelocity>> getItemVelocity() async {
    final rows = await _db.getItemVelocity();
    return rows
        .map(
          (row) => ItemVelocity(
            name: row['name'] as String? ?? '',
            stock: (row['quantity'] as num?)?.toInt() ?? 0,
            weeklySales: (row['weekly_sales'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList();
  }

  Future<List<List<int>>> getWeeklySalesBuckets() async {
    final rows = await _db.getSalesLast28Days();
    // bucket[0] = oldest week, bucket[3] = current week
    final buckets = List.generate(4, (_) => <int>[]);
    for (final row in rows) {
      final soldAt = DateTime.parse(row['sold_at'] as String);
      final ageDays = DateTime.now().difference(soldAt).inDays;
      final weekIndex = 3 - ageDays ~/ 7;
      if (weekIndex >= 0 && weekIndex < 4) {
        buckets[weekIndex].add((row['quantity_sold'] as num?)?.toInt() ?? 0);
      }
    }
    return buckets;
  }

  Future<List<SeasonalRecommendation>> getSeasonalRecommendations() async {
    final month = DateTime.now().month;
    final rows = await _db.getSeasonalRecommendations(month);
    return rows.map(SeasonalRecommendation.fromMap).toList();
  }

  Future<MonthlySummary> getMonthlySummary(int year, int month) async {
    final summary = await _db.getMonthlySalesSummary(year, month);
    final topItem = await _db.getTopItemForMonth(year, month);
    final revenue = (summary['revenue'] as num?)?.toDouble() ?? 0.0;
    final cogs = (summary['cogs'] as num?)?.toDouble() ?? 0.0;
    return MonthlySummary(
      revenue: revenue,
      profit: revenue - cogs,
      units: (summary['units'] as num?)?.toInt() ?? 0,
      transactions: (summary['trans_count'] as num?)?.toInt() ?? 0,
      topItemName: topItem?['name'] as String?,
      topItemQty:
          topItem == null ? null : (topItem['total_qty'] as num?)?.toInt(),
    );
  }

  Future<List<DailySalePoint>> getDailySalesForMonth(
    int year,
    int month,
  ) async {
    final rows = await _db.getDailySalesForMonth(year, month);
    return rows.map((row) {
      final day = int.tryParse(row['day'] as String? ?? '') ?? 1;
      return DailySalePoint(
        day: DateTime(year, month, day),
        total: (row['daily_total'] as num?)?.toDouble() ?? 0.0,
      );
    }).toList();
  }

  // ------------------------------------------------------------------
  // Sales history / voiding
  // ------------------------------------------------------------------

  Future<List<TransactionSummary>> getTransactions({int limit = 100}) async {
    final rows = await _db.getTransactions(limit: limit);
    return rows.map(TransactionSummary.fromMap).toList();
  }

  Future<List<TransactionLine>> getTransactionLines(
    String transactionId,
  ) async {
    final rows = await _db.getTransactionLines(transactionId);
    return rows.map(TransactionLine.fromMap).toList();
  }

  /// Soft-voids a receipt and restores stock. Returns false when the
  /// transaction id is unknown.
  Future<bool> voidTransaction(String transactionId) async {
    final affected = await _db.voidTransaction(transactionId);
    return affected > 0;
  }
}
