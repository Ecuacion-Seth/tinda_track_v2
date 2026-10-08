class DashboardStats {
  final int totalItems;
  final int lowStockCount;
  final double todaysRevenue;
  final double todaysProfit;
  final int expiringItemCount;

  const DashboardStats({
    required this.totalItems,
    required this.lowStockCount,
    required this.todaysRevenue,
    this.todaysProfit = 0.0,
    this.expiringItemCount = 0,
  });
}

class DailySalePoint {
  final DateTime day;
  final double total;

  const DailySalePoint({required this.day, required this.total});
}

class ItemVelocity {
  final String name;
  final int stock;
  final int weeklySales;

  const ItemVelocity({
    required this.name,
    required this.stock,
    required this.weeklySales,
  });

  double get dailyRate => weeklySales / 7.0;
}

class MonthlySummary {
  final double revenue;
  final double profit; // gross profit after COGS
  final int units;
  final int transactions;
  final String? topItemName;
  final int? topItemQty;

  const MonthlySummary({
    required this.revenue,
    this.profit = 0.0,
    required this.units,
    required this.transactions,
    this.topItemName,
    this.topItemQty,
  });

  double get marginPercent =>
      revenue > 0 ? (profit / revenue) * 100 : 0.0;
}
