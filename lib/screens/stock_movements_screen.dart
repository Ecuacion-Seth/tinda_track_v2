import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../repositories/item_repository.dart';

enum MovementFilter { all, restock, sale, voidRestore, unpack }

class StockMovementsScreen extends StatefulWidget {
  final String? initialItemId;
  final String? initialItemName;

  const StockMovementsScreen({
    super.key,
    this.initialItemId,
    this.initialItemName,
  });

  @override
  State<StockMovementsScreen> createState() => _StockMovementsScreenState();
}

class _StockMovementsScreenState extends State<StockMovementsScreen> {
  List<Map<String, dynamic>> _movements = [];
  bool _isLoading = true;
  String? _errorMessage;
  MovementFilter _selectedFilter = MovementFilter.all;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadMovements();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMovements() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = context.read<ItemRepository>();
      final logs = await repo.getStockMovementsWithDetails(
        itemId: widget.initialItemId,
        limit: 200,
      );
      if (mounted) {
        setState(() {
          _movements = logs;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> get _filteredMovements {
    final query = _searchController.text.trim().toLowerCase();
    return _movements.where((m) {
      final itemName = (m['item_name'] as String? ?? '').toLowerCase();
      final reason = (m['reason'] as String? ?? '').toLowerCase();

      if (query.isNotEmpty &&
          !itemName.contains(query) &&
          !reason.contains(query)) {
        return false;
      }

      final qty = (m['qty_change'] as num?)?.toInt() ?? 0;
      switch (_selectedFilter) {
        case MovementFilter.all:
          return true;
        case MovementFilter.restock:
          return qty > 0 &&
              (reason.contains('restock') || reason.contains('shipment'));
        case MovementFilter.sale:
          return qty < 0 && reason.contains('sale');
        case MovementFilter.voidRestore:
          return reason.contains('void');
        case MovementFilter.unpack:
          return reason.contains('tingi') || reason.contains('unpack');
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.initialItemName != null
        ? 'Stock Audit: ${widget.initialItemName}'
        : 'Stock Movements Audit';

    final theme = Theme.of(context);
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final dateFormat = DateFormat('MMM d, y • h:mm a');

    final movements = _filteredMovements;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadMovements,
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter & Search bar
          Container(
            color: theme.colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search by item name or reason...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('All', MovementFilter.all),
                      const SizedBox(width: 6),
                      _buildFilterChip('Restocks (+)', MovementFilter.restock),
                      const SizedBox(width: 6),
                      _buildFilterChip('Sales (-)', MovementFilter.sale),
                      const SizedBox(width: 6),
                      _buildFilterChip('Tingi Unpack', MovementFilter.unpack),
                      const SizedBox(width: 6),
                      _buildFilterChip('Void Restores', MovementFilter.voidRestore),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Movements List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 48,
                                color: Colors.red.shade300,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _loadMovements,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : movements.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.inventory_outlined,
                                    size: 56,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No stock movements found.',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Restocks, sales, tingi unpacks, and void actions will be recorded here.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadMovements,
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              itemCount: movements.length,
                              itemBuilder: (context, index) {
                                final m = movements[index];
                                final qty = (m['qty_change'] as num?)?.toInt() ?? 0;
                                final isPositive = qty > 0;
                                final itemName = m['item_name'] as String? ?? 'Item';
                                final reason = m['reason'] as String? ?? 'Movement';
                                final dateStr = m['date'] as String? ?? '';
                                final costPerUnit = (m['cost_per_unit'] as num?)?.toDouble() ?? 0.0;
                                final supplier = m['supplier_name'] as String?;

                                DateTime? parsedDate;
                                try {
                                  parsedDate = DateTime.parse(dateStr);
                                } catch (_) {}

                                final formattedDate = parsedDate != null
                                    ? dateFormat.format(parsedDate)
                                    : dateStr;

                                return Card(
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  elevation: 0.5,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        // Badge
                                        Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: isPositive
                                                ? Colors.green.shade100
                                                : Colors.red.shade100,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            isPositive ? '+$qty' : '$qty',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 15,
                                              color: isPositive
                                                  ? Colors.green.shade900
                                                  : Colors.red.shade900,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                itemName,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                reason,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Row(
                                                children: [
                                                  Icon(
                                                    Icons.schedule,
                                                    size: 13,
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant
                                                        .withValues(alpha: 0.7),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    formattedDate,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: theme.colorScheme
                                                          .onSurfaceVariant
                                                          .withValues(alpha: 0.8),
                                                    ),
                                                  ),
                                                  if (costPerUnit > 0) ...[
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      '• Cost: ${currency.format(costPerUnit)}',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                  if (supplier != null &&
                                                      supplier.isNotEmpty) ...[
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      '• $supplier',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, MovementFilter filter) {
    final isSelected = _selectedFilter == filter;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedFilter = filter),
      visualDensity: VisualDensity.compact,
    );
  }
}
