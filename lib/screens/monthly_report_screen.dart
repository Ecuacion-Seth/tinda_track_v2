import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/summary_models.dart';
import '../repositories/sales_repository.dart';
import '../widgets/stat_tile.dart';

class MonthlyReportScreen extends StatefulWidget {
  const MonthlyReportScreen({super.key});

  @override
  State<MonthlyReportScreen> createState() => _MonthlyReportScreenState();
}

class _MonthlyReportScreenState extends State<MonthlyReportScreen> {
  late DateTime _selectedMonth;
  bool _isLoading = true;
  MonthlySummary? _summary;
  List<DailySalePoint> _dailySales = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final repo = context.read<SalesRepository>();
    try {
      final summary = await repo.getMonthlySummary(
        _selectedMonth.year,
        _selectedMonth.month,
      );
      final daily = await repo.getDailySalesForMonth(
        _selectedMonth.year,
        _selectedMonth.month,
      );
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _dailySales = daily;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  void _shiftMonth(int direction) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + direction,
      );
    });
    _loadData();
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _selectedMonth.year == now.year && _selectedMonth.month == now.month;
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final s = _summary;

    return Scaffold(
      appBar: AppBar(title: const Text('Monthly Report')),
      body: Column(
        children: [
          Container(
            color: Theme.of(context).colorScheme.primaryContainer,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.chevron_left,
                    size: 32,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  onPressed: () => _shiftMonth(-1),
                ),
                Text(
                  DateFormat('MMMM yyyy').format(_selectedMonth),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.chevron_right,
                    size: 32,
                    color: _isCurrentMonth
                        ? Theme.of(context).colorScheme.onPrimaryContainer.withValues(alpha: 0.38)
                        : Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  onPressed: _isCurrentMonth ? null : () => _shiftMonth(1),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadData,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(10),
                      children: [
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          childAspectRatio: 1.5,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          children: [
                            StatTile(
                              icon: Icons.payments,
                              label: 'Revenue',
                              value: currency.format(s?.revenue ?? 0),
                              color: Colors.teal.shade700,
                            ),
                            StatTile(
                              icon: Icons.trending_up,
                              label: 'Gross Profit',
                              value: currency.format(s?.profit ?? 0),
                              color: (s?.profit ?? 0) >= 0
                                  ? Colors.green.shade600
                                  : Colors.red.shade500,
                            ),
                            StatTile(
                              icon: Icons.percent,
                              label: 'Margin',
                              value: '${(s?.marginPercent ?? 0).toStringAsFixed(1)}%',
                              color: Colors.deepPurple.shade400,
                            ),
                            StatTile(
                              icon: Icons.shopping_bag_outlined,
                              label: 'Units Sold',
                              value: '${s?.units ?? 0}',
                              color: Colors.blue.shade600,
                            ),
                            StatTile(
                              icon: Icons.receipt_long,
                              label: 'Transactions',
                              value: '${s?.transactions ?? 0}',
                              color: Colors.amber.shade800,
                            ),
                            StatTile(
                              icon: Icons.star_outline,
                              label: 'Top Item',
                              value: s?.topItemName ?? 'No Sales',
                              detail: s?.topItemQty == null
                                  ? null
                                  : '${s?.topItemQty} units',
                              color: Colors.orange.shade700,
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Daily Revenue — ${DateFormat('MMMM').format(_selectedMonth)}',
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
                            child: SizedBox(
                              height: 250,
                              child: _DailyChart(points: _dailySales),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DailyChart extends StatelessWidget {
  final List<DailySalePoint> points;

  const _DailyChart({required this.points});

  @override
  Widget build(BuildContext context) {
    final daysInMonth = points.isEmpty
        ? 30
        : DateTime(points.first.day.year, points.first.day.month + 1, 0).day;

    final totalsByDay = <int, double>{
      for (final p in points) p.day.day: p.total,
    };
    final values = List.generate(daysInMonth, (i) => totalsByDay[i + 1] ?? 0.0);
    final maxY = values.fold(0.0, (a, b) => a > b ? a : b) * 1.2;

    if (values.every((v) => v == 0)) {
      return const Center(child: Text('No sales recorded this month.'));
    }

    return BarChart(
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
                NumberFormat.compactCurrency(symbol: '₱', decimalDigits: 1).format(value),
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
                final day = value.toInt() + 1;
                if (value % 5 != 0 || day > daysInMonth) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('$day', style: const TextStyle(fontSize: 11)),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
              'Day ${group.x.toInt() + 1}\n${NumberFormat.currency(symbol: '₱', decimalDigits: 2).format(rod.toY)}',
              const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ),
        barGroups: List.generate(daysInMonth, (index) {
          return BarChartGroupData(
            x: index,
            barRods: [
              BarChartRodData(
                toY: values[index],
                width: 8,
                borderRadius: BorderRadius.circular(3),
                color: Colors.amber.shade700,
              ),
            ],
          );
        }),
      ),
    );
  }
}
