import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/seasonal_recommendation.dart';
import '../models/summary_models.dart';
import '../providers/inventory_provider.dart';
import '../repositories/sales_repository.dart';
import '../services/sales_predictor.dart';
import '../widgets/stat_card.dart';
import 'monthly_report_screen.dart';
import 'settings_screen.dart';

class _Insight {
  final int tier; // 1 = urgent red, 2 = warning orange, 3 = info blue
  final IconData icon;
  final String title;
  final String subtitle;

  const _Insight(this.tier, this.icon, this.title, this.subtitle);
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isLoading = true;
  double _todaysRevenue = 0;
  double _todaysProfit = 0;
  // Whole-catalog counts from SQL (the inventory list only holds one page).
  int _totalItems = 0;
  int _lowStockCount = 0;
  int _expiringCount = 0;
  List<DailySalePoint> _last7Days = [];
  List<double> _projections = [];
  List<_Insight> _insights = [];

  late final InventoryProvider _inventory;
  bool _countsInFlight = false;

  @override
  void initState() {
    super.initState();
    _inventory = context.read<InventoryProvider>();
    // Keep the item tiles current when stock changes elsewhere in the app.
    _inventory.addListener(_refreshCounts);
    _loadData();
  }

  @override
  void dispose() {
    _inventory.removeListener(_refreshCounts);
    super.dispose();
  }

  Future<void> _refreshCounts() async {
    if (_countsInFlight || _inventory.isLoading) return;
    _countsInFlight = true;
    try {
      final stats = await context.read<SalesRepository>().getDashboardStats();
      if (!mounted) return;
      setState(() {
        _totalItems = stats.totalItems;
        _lowStockCount = stats.lowStockCount;
        _expiringCount = stats.expiringItemCount;
      });
    } catch (_) {
      // Counts refresh again on the next change or pull-to-refresh.
    } finally {
      _countsInFlight = false;
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final salesRepo = context.read<SalesRepository>();
    final inventory = context.read<InventoryProvider>();

    if (inventory.items.isEmpty && !inventory.isLoading) {
      await inventory.refresh();
    }

    try {
      final stats = await salesRepo.getDashboardStats();
      final daily = await salesRepo.getDailySalesLast7Days();
      final buckets = await salesRepo.getWeeklySalesBuckets();
      final velocity = await salesRepo.getItemVelocity();
      final seasonal = await salesRepo.getSeasonalRecommendations();

      if (!mounted) return;

      final forecast = const SalesPredictor().forecast(
        history: daily,
        velocityItems: velocity,
        horizonDays: 3,
      );

      setState(() {
        _todaysRevenue = stats.todaysRevenue;
        _todaysProfit = stats.todaysProfit;
        _totalItems = stats.totalItems;
        _lowStockCount = stats.lowStockCount;
        _expiringCount = stats.expiringItemCount;
        _last7Days = daily;
        _projections = forecast.projections;
        _insights = _buildInsights(
          seasonal,
          buckets,
          velocity,
          stats.expiringItemCount,
          forecast,
        );
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  List<_Insight> _buildInsights(
    List<SeasonalRecommendation> seasonal,
    List<List<int>> weeklyBuckets,
    List<ItemVelocity> velocity,
    int expiringCount,
    SalesForecastResult forecast,
  ) {
    final insights = <_Insight>[];

    // Expiring / Expired items
    if (expiringCount > 0) {
      insights.add(
        _Insight(
          1,
          Icons.hourglass_bottom,
          '$expiringCount item${expiringCount == 1 ? '' : 's'} expiring soon or past expiry',
          'Review inventory to sell or discard before/after expiry.',
        ),
      );
    }

    // Predictive ML Restock Recommendations from GBDT
    for (final rec in forecast.restockRecommendations.take(2)) {
      final icon = rec.urgency == 'Critical'
          ? Icons.warning_amber_rounded
          : Icons.trending_up;
      final tier = rec.urgency == 'Critical' ? 1 : 2;
      insights.add(
        _Insight(
          tier,
          icon,
          '${rec.itemName}: Restock +${rec.recommendedReorderQty} units',
          'Stock runs out in ~${rec.daysUntilStockout.toStringAsFixed(1)} days (Daily burn: ${rec.dailyBurnRate.toStringAsFixed(1)}/day).',
        ),
      );
    }

    for (final rec in seasonal.take(2)) {
      insights.add(
        _Insight(
          rec.urgency,
          Icons.event_available,
          '${rec.eventName}: stock ${rec.productName}',
          'Seasonal demand expected in ${rec.weeksBefore} week(s). ${rec.category}.',
        ),
      );
    }

    if (weeklyBuckets.length == 4) {
      double totalOf(List<int> bucket) => bucket.fold(0, (sum, qty) => sum + qty);
      final w1 = totalOf(weeklyBuckets[0]);
      final w0 = totalOf(weeklyBuckets[3]);
      if (w0 > 5 && w0 >= w1 * 1.3) {
        insights.add(
          _Insight(
            3,
            Icons.trending_up,
            'Sales are rising',
            'This week is up vs. the prior week ($w0 vs $w1 units sold).',
          ),
        );
      } else if (w1 > 10 && w0 <= w1 * 0.6) {
        insights.add(
          _Insight(
            2,
            Icons.trending_down,
            'Sales are slowing',
            'This week dropped to $w0 units from $w1 last week.',
          ),
        );
      }
    }

    for (final v in velocity.take(20)) {
      if (v.stock <= 0) {
        insights.add(
          _Insight(
            1,
            Icons.error_outline,
            '${v.name} is out of stock',
            'It sold ${v.weeklySales} unit(s) this week. Restock soon.',
          ),
        );
      } else if (v.dailyRate > 0) {
        final daysLeft = v.stock / v.dailyRate;
        if (daysLeft <= 3) {
          insights.add(
            _Insight(
              1,
              Icons.local_shipping,
              '${v.name} runs out in ~${daysLeft.toStringAsFixed(1)} days',
              '${v.stock} left, selling ~${v.dailyRate.toStringAsFixed(1)}/day.',
            ),
          );
        }
      }
    }

    insights.sort((a, b) => a.tier.compareTo(b.tier));
    return insights.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final inventory = context.watch<InventoryProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Analytics'),
        actions: [
          IconButton(
            tooltip: 'Monthly Report',
            icon: const Icon(Icons.insert_chart_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const MonthlyReportScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings & Backups',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                HapticFeedback.selectionClick();
                await Future.wait([_loadData(), inventory.refresh()]);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(10),
                children: [
                  // Top stats row: Items, Low Stock, Today's Revenue
                  Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          icon: Icons.inventory_2,
                          label: 'Total Items',
                          value: '$_totalItems',
                          color: Colors.teal,
                        ),
                      ),
                      Expanded(
                        child: StatCard(
                          icon: Icons.warning_amber_rounded,
                          label: 'Low Stock',
                          value: '$_lowStockCount',
                          color: _lowStockCount > 0
                              ? Colors.red.shade400
                              : Colors.grey,
                        ),
                      ),
                      Expanded(
                        child: StatCard(
                          icon: Icons.payments,
                          label: "Today's Sales",
                          value: currency.format(_todaysRevenue),
                          color: Colors.amber.shade800,
                        ),
                      ),
                    ],
                  ),
                  // Profit row
                  Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          icon: Icons.trending_up,
                          label: "Today's Profit",
                          value: currency.format(_todaysProfit),
                          color: _todaysProfit >= 0 ? Colors.green.shade600 : Colors.red.shade400,
                        ),
                      ),
                      if (_expiringCount > 0)
                        Expanded(
                          child: StatCard(
                            icon: Icons.hourglass_bottom,
                            label: 'Expiring Soon',
                            value: '$_expiringCount item${_expiringCount == 1 ? '' : 's'}',
                            color: Colors.orange.shade700,
                          ),
                        ),
                    ],
                  ),
                  _sectionHeader('Revenue - Last 7 Days & Projection'),
                  _RevenueChart(
                    history: _last7Days,
                    projections: _projections,
                  ),
                  _sectionHeader('Smart Insights'),
                  if (_insights.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Data normalizing. Check back tomorrow for trends.',
                          style: TextStyle(
                            fontSize: 16,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (int i = 0; i < _insights.length; i++) ...[
                            _InsightTile(insight: _insights[i]),
                            if (i != _insights.length - 1) const Divider(height: 1, indent: 16),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _InsightTile extends StatelessWidget {
  final _Insight insight;

  const _InsightTile({required this.insight});

  Color get color {
    switch (insight.tier) {
      case 1:
        return Colors.red.shade400;
      case 2:
        return Colors.orange.shade400;
      default:
        return Colors.blue.shade300;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(insight.icon, color: color),
      ),
      title: Text(insight.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      subtitle: Text(insight.subtitle, style: const TextStyle(fontSize: 14)),
    );
  }
}

class _RevenueChart extends StatelessWidget {
  final List<DailySalePoint> history;
  final List<double> projections;

  const _RevenueChart({required this.history, required this.projections});

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.compactCurrency(symbol: '₱', decimalDigits: 1);
    final labels = [
      ...history.map((p) => DateFormat.E().format(p.day)),
      ...List.generate(projections.length, (_) => '+'),
    ];
    final values = [
      ...history.map((p) => p.total),
      ...projections,
    ];
    final maxY =
        (values.isEmpty ? 0.0 : values.reduce((a, b) => a > b ? a : b)) * 1.2;

    if (values.isEmpty || values.every((v) => v == 0)) {
      return const Card(
        child: SizedBox(
          height: 120,
          child: Center(child: Text('No sales recorded yet.')),
        ),
      );
    }

    final barGroups = List.generate(values.length, (index) {
      final isProjected = index >= history.length;
      return BarChartGroupData(
        x: index,
        barRods: [
          BarChartRodData(
            toY: values[index],
            width: 16,
            borderRadius: BorderRadius.circular(4),
            color: isProjected ? Colors.teal.shade300 : Colors.amber.shade600,
          ),
        ],
      );
    });

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _legendDot(Colors.amber.shade600, 'Past'),
                const SizedBox(width: 16),
                _legendDot(Colors.teal.shade300, 'Projected'),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 250,
              child: BarChart(
                BarChartData(
                  maxY: maxY <= 0 ? 100 : maxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: Colors.grey.withValues(alpha: 0.25),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 44,
                        getTitlesWidget: (value, meta) => Text(
                          currency.format(value),
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                    rightTitles: const AxisTitles(),
                    topTitles: const AxisTitles(),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index < 0 || index >= labels.length || value % 1 != 0) {
                            return const SizedBox.shrink();
                          }
                          final isProjected = index >= history.length;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              labels[index],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isProjected ? FontWeight.bold : FontWeight.normal,
                                color: isProjected
                                    ? Colors.tealAccent.shade700
                                    : Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final index = group.x.toInt();
                        final prefix = index >= history.length ? 'Projected\n' : '';
                        return BarTooltipItem(
                          '$prefix${NumberFormat.currency(symbol: '₱', decimalDigits: 2).format(rod.toY)}',
                          const TextStyle(color: Colors.white, fontSize: 13),
                        );
                      },
                    ),
                  ),
                  barGroups: barGroups,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 13)),
      ],
    );
  }
}
