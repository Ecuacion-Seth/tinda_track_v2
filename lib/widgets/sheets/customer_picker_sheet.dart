import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../repositories/item_repository.dart';
import '../../screens/customers_screen.dart';
import '../../utils/formatters.dart';

/// Modal sheet for selecting a customer when charging a sale to Utang (credit).
class CustomerPickerSheet extends StatelessWidget {
  final double totalAmount;

  const CustomerPickerSheet({super.key, required this.totalAmount});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (ctx, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Select Customer for Utang',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'New Customer',
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CustomersScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: CustomerList(
              scrollController: scrollController,
              onSelect: (customerId) => Navigator.of(context).pop(customerId),
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerList extends StatefulWidget {
  final ScrollController scrollController;
  final void Function(String customerId) onSelect;

  const CustomerList({
    super.key,
    required this.scrollController,
    required this.onSelect,
  });

  @override
  State<CustomerList> createState() => _CustomerListState();
}

class _CustomerListState extends State<CustomerList> {
  List<Map<String, dynamic>> _customers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<ItemRepository>();
    final list = await repo.getAllCustomers();
    if (mounted) {
      setState(() {
        _customers = list
            .map((c) => {'id': c.id, 'name': c.name, 'debt': c.totalDebt})
            .toList();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_customers.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No customers yet. Add one in the Customer Ledger.'),
        ),
      );
    }
    return ListView.separated(
      controller: widget.scrollController,
      itemCount: _customers.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final c = _customers[index];
        final debt = (c['debt'] as num).toDouble();
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            child: Text(
              (c['name'] as String).substring(0, 1).toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          title: Text(
            c['name'] as String,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            debt > 0
                ? 'Current utang: ${AppFormatters.peso(debt)}'
                : 'No outstanding balance',
            style: TextStyle(
              color: debt > 0 ? Colors.red.shade400 : Colors.green.shade600,
            ),
          ),
          onTap: () => widget.onSelect(c['id'] as String),
        );
      },
    );
  }
}
