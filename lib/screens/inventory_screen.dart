import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/item.dart';
import '../providers/inventory_provider.dart';
import '../repositories/item_repository.dart';
import '../utils/formatters.dart';
import '../widgets/dialogs/restock_dialog.dart';
import '../widgets/dialogs/unpack_tingi_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/low_stock_badge.dart';
import 'add_item_screen.dart';
import 'edit_item_screen.dart';
import 'restock_scan_screen.dart';
import 'stock_movements_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  String _searchQuery = '';
  String? _selectedCategory; // null = All

  /// While a search or category filter is active, results come from the
  /// database (whole catalog) rather than the provider's paged list.
  List<Item>? _searchResults;
  Timer? _searchDebounce;
  int _searchSeq = 0;
  late final InventoryProvider _inventory;

  bool get _isFiltering =>
      _searchQuery.trim().isNotEmpty || _selectedCategory != null;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _inventory = context.read<InventoryProvider>();
    // Re-run the active search after any add/edit/restock/delete.
    _inventory.addListener(_onInventoryChanged);
  }

  @override
  void dispose() {
    _inventory.removeListener(_onInventoryChanged);
    _searchDebounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onInventoryChanged() {
    if (_isFiltering && !_inventory.isLoading) _scheduleSearch();
  }

  void _setFilters({String? query, String? category, bool clearCategory = false}) {
    setState(() {
      if (query != null) _searchQuery = query;
      if (clearCategory) {
        _selectedCategory = null;
      } else if (category != null) {
        _selectedCategory = category;
      }
      if (!_isFiltering) _searchResults = null;
    });
    _scheduleSearch();
  }

  void _scheduleSearch() {
    _searchDebounce?.cancel();
    if (!_isFiltering) return;
    _searchDebounce = Timer(const Duration(milliseconds: 250), _runSearch);
  }

  Future<void> _runSearch() async {
    final seq = ++_searchSeq;
    try {
      final results = await context.read<ItemRepository>().getItemsPaged(
            limit: 500,
            query: _searchQuery.trim(),
            categoryId: _selectedCategory,
          );
      // Ignore responses that arrive after a newer search started.
      if (!mounted || seq != _searchSeq || !_isFiltering) return;
      setState(() => _searchResults = results);
    } catch (_) {
      // Keep showing the locally filtered list.
    }
  }

  void _onScroll() {
    if (_isFiltering) return; // search results are not paged
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200) {
      context.read<InventoryProvider>().loadNextPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final items = inventory.items;
    // Until the database search answers, filter what is already loaded.
    final filtered = _isFiltering
        ? (_searchResults ?? items.where(_matchesFilters).toList())
        : items;
    final showPagingSpinner = !_isFiltering && inventory.isLoadingMore;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventory'),
        actions: [
          IconButton(
            tooltip: 'Stock Movement History',
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StockMovementsScreen(),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Scan to Restock',
            icon: const Icon(Icons.camera_alt_outlined),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RestockScanScreen(),
                ),
              );
              if (context.mounted) {
                context.read<InventoryProvider>().refresh();
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'inventory_add',
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AddItemScreen()),
          );
          if (context.mounted) {
            context.read<InventoryProvider>().refresh();
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Item'),
      ),
      body: inventory.isLoading && items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : inventory.error != null && items.isEmpty
          ? EmptyState(
              icon: Icons.cloud_off,
              headline: 'Could not load inventory',
              hint: 'Pull down to retry or restart the app.',
            )
          : items.isEmpty
          ? const EmptyState(
              icon: Icons.inventory_2_outlined,
              headline: 'No items yet',
              hint: 'Tap "Add Item" to create your first product.',
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search items or barcode...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                _setFilters(query: '');
                              },
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onChanged: (value) => _setFilters(query: value),
                  ),
                ),
                SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          selected: _selectedCategory == null,
                          label: const Text('All'),
                          onSelected: (_) => _setFilters(clearCategory: true),
                        ),
                      ),
                      for (final category in inventory.categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            selected: _selectedCategory == category.id,
                            label: Text(category.name),
                            onSelected: (_) => _selectedCategory == category.id
                                ? _setFilters(clearCategory: true)
                                : _setFilters(category: category.id),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const EmptyState(
                          icon: Icons.search_off,
                          headline: 'No matches found',
                          hint: 'Try a different search term or clear the filters.',
                        )
                      : RefreshIndicator(
                          onRefresh: () =>
                              context.read<InventoryProvider>().refresh(),
                          child: ListView.separated(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: filtered.length + (showPagingSpinner ? 1 : 0),
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              if (index >= filtered.length) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                                );
                              }
                              final item = filtered[index];
                              return _ItemTile(item: item);
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  bool _matchesFilters(Item item) {
    if (_selectedCategory != null && item.categoryId != _selectedCategory) {
      return false;
    }
    if (_searchQuery.trim().isEmpty) return true;
    final q = _searchQuery.trim().toLowerCase();
    return item.name.toLowerCase().contains(q) ||
        (item.barcode ?? '').toLowerCase().contains(q);
  }
}

class _ItemTile extends StatelessWidget {
  final Item item;

  const _ItemTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final priceText = AppFormatters.peso(item.price);

    return Dismissible(
      key: ValueKey('item-${item.id}'),
      background: _swipeBackground(
        color: Colors.green.shade600,
        icon: Icons.add_circle_outline,
        label: 'RESTOCK',
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _swipeBackground(
        color: Colors.red.shade400,
        icon: Icons.delete_outline,
        label: 'DELETE',
        alignment: Alignment.centerRight,
      ),
      confirmDismiss: (direction) => _handleSwipe(context, direction),
      movementDuration: const Duration(milliseconds: 250),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          radius: 26,
          backgroundColor: Colors.amber.shade100,
          child: Icon(
            Icons.inventory_2_outlined,
            size: 28,
            color: Colors.amber.shade800,
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                ),
                if (item.isTingi)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.amber.shade700, width: 0.8),
                    ),
                    child: Text(
                      'Tingi (${item.piecesPerUnit}x)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              priceText,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.teal.shade700,
              ),
            ),
            LowStockBadge(item: item),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Stock',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                Text(
                  '${item.quantity}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: item.isLowStock
                        ? Colors.red.shade400
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            if (item.isTingi)
              IconButton(
                tooltip: 'Unpack Box into Pieces',
                icon: const Icon(Icons.unarchive_outlined),
                color: Colors.deepOrange.shade600,
                onPressed: () => _showUnpackDialog(context),
              ),
            IconButton(
              tooltip: 'Restock',
              iconSize: 32,
              icon: Icon(Icons.add_circle, color: Colors.green.shade600),
              onPressed: () => _showRestockDialog(context),
            ),
          ],
        ),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => EditItemScreen(item: item)),
          );
          if (context.mounted) {
            context.read<InventoryProvider>().refresh();
          }
        },
      ),
    );
  }

  Widget _swipeBackground({
    required Color color,
    required IconData icon,
    required String label,
    required Alignment alignment,
  }) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 30),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _handleSwipe(
    BuildContext context,
    DismissDirection direction,
  ) async {
    if (direction == DismissDirection.startToEnd) {
      HapticFeedback.mediumImpact();
      // Restock: open the dialog but never dismiss the tile.
      await _showRestockDialog(context);
      return false;
    }
    HapticFeedback.heavyImpact();
    return _confirmDelete(context);
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final inventory = context.read<InventoryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Item?'),
        content: Text(
          '${item.name} will be removed from inventory permanently.\n\n'
          'Stock: ${item.quantity} · \u20B1${item.price.toStringAsFixed(2)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade400,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return false;

    final success = await inventory.deleteItem(item.id);
    if (!context.mounted) return false;

    if (!success) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not delete ${item.name}. Try again.'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text('${item.name} deleted'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return true;
  }

  Future<void> _showRestockDialog(BuildContext context) async {
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.of(context);
    final inventory = context.read<InventoryProvider>();

    // The dialog widget owns its controller; it pops with the added quantity.
    final added = await showDialog<int>(
      context: context,
      builder: (_) => RestockDialog(item: item),
    );

    if (added == null || !context.mounted) return;

    final newQty = await inventory.restock(item.id, added);

    if (!context.mounted) return;
    messenger.showSnackBar(
      newQty != null
          ? SnackBar(
              content: Text('Added $added to ${item.name} • Stock: $newQty'),
              behavior: SnackBarBehavior.floating,
            )
          : SnackBar(
              content: Text('Could not restock ${item.name}. Try again.'),
              backgroundColor: Colors.red.shade400,
              behavior: SnackBarBehavior.floating,
            ),
    );
  }

  Future<void> _showUnpackDialog(BuildContext context) async {
    HapticFeedback.selectionClick();
    final inventory = context.read<InventoryProvider>();
    // Look the parent up in the database: it may not be in the loaded page,
    // and its live stock is what the unpack check needs.
    final parentId = item.parentItemId;
    final parent = parentId == null
        ? null
        : await context.read<ItemRepository>().getItemById(parentId);
    if (!context.mounted) return;

    if (parent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Parent wholesale item not found in inventory.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (parent.quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cannot unpack: "${parent.name}" is out of stock.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final boxes = await showDialog<int>(
      context: context,
      builder: (_) => UnpackTingiDialog(childItem: item, parentItem: parent),
    );

    if (boxes == null || boxes <= 0 || !context.mounted) return;

    final success = await inventory.unpackTingi(
      parentItem: parent,
      childItem: item,
      boxCount: boxes,
    );
    if (!context.mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unpacked $boxes box(es) \u2192 +${boxes * item.piecesPerUnit} ${item.name}'),
          backgroundColor: Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Failed to unpack boxes. Check stock levels.'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
