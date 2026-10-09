import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/item.dart';
import '../providers/inventory_provider.dart';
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

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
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
    final filtered = items.where(_matchesFilters).toList();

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
                                setState(() => _searchQuery = '');
                              },
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onChanged: (value) => setState(() => _searchQuery = value),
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
                          onSelected: (_) =>
                              setState(() => _selectedCategory = null),
                        ),
                      ),
                      for (final category in inventory.categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            selected: _selectedCategory == category.id,
                            label: Text(category.name),
                            onSelected: (_) => setState(
                              () => _selectedCategory =
                                  _selectedCategory == category.id
                                  ? null
                                  : category.id,
                            ),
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
                            itemCount: filtered.length + (inventory.isLoadingMore ? 1 : 0),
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
    final priceText = '\u20B1${item.price.toStringAsFixed(2)}';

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
      builder: (_) => _RestockDialog(item: item),
    );

    if (added == null || !context.mounted) return;

    await inventory.restock(item.id, added);

    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('Added $added to ${item.name}'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showUnpackDialog(BuildContext context) async {
    HapticFeedback.selectionClick();
    final inventory = context.read<InventoryProvider>();
    Item? parent;
    try {
      parent = inventory.items.firstWhere((i) => i.id == item.parentItemId);
    } catch (_) {
      parent = null;
    }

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
      builder: (_) => _UnpackTingiDialog(childItem: item, parentItem: parent!),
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

/// Restock quantity dialog. Owns its text controller so it is disposed only
/// after the dialog route has fully exited (avoids use-after-dispose during
/// the closing animation).
class _RestockDialog extends StatefulWidget {
  final Item item;

  const _RestockDialog({required this.item});

  @override
  State<_RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends State<_RestockDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(int.parse(_controller.text));
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Restock ${widget.item.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Current stock: ${widget.item.quantity}'),
            const SizedBox(height: 12),
            TextFormField(
              autofocus: true,
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Quantity to add',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final qty = int.tryParse(value ?? '');
                if (qty == null || qty <= 0) {
                  return 'Enter a number greater than 0';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Add Stock'),
        ),
      ],
    );
  }
}

/// Dialog to break down parent wholesale boxes into retail tingi units.
class _UnpackTingiDialog extends StatefulWidget {
  final Item childItem;
  final Item parentItem;

  const _UnpackTingiDialog({
    required this.childItem,
    required this.parentItem,
  });

  @override
  State<_UnpackTingiDialog> createState() => _UnpackTingiDialogState();
}

class _UnpackTingiDialogState extends State<_UnpackTingiDialog> {
  final _controller = TextEditingController(text: '1');
  final _formKey = GlobalKey<FormState>();
  int _boxes = 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_boxes);
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final piecesProduced = _boxes * widget.childItem.piecesPerUnit;

    return AlertDialog(
      title: Text('Unpack for Tingi: ${widget.childItem.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Parent item: ${widget.parentItem.name}\nAvailable boxes: ${widget.parentItem.quantity}',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            Text(
              'Conversion rate: 1 box = ${widget.childItem.piecesPerUnit} pieces',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            TextFormField(
              autofocus: true,
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (val) {
                setState(() {
                  _boxes = int.tryParse(val) ?? 0;
                });
              },
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Number of boxes to unpack',
                border: const OutlineInputBorder(),
                helperText: 'Yields +$piecesProduced pcs to ${widget.childItem.name}',
              ),
              validator: (value) {
                final qty = int.tryParse(value ?? '');
                if (qty == null || qty <= 0) {
                  return 'Enter at least 1 box';
                }
                if (qty > widget.parentItem.quantity) {
                  return 'Only ${widget.parentItem.quantity} boxes available';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.unarchive_outlined),
          onPressed: widget.parentItem.quantity > 0 ? _submit : null,
          label: const Text('Unpack Box'),
        ),
      ],
    );
  }
}
