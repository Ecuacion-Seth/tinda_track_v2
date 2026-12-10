import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../repositories/item_repository.dart';
import '../utils/formatters.dart';
import '../widgets/dialogs/customer_form_dialog.dart';
import 'customer_ledger_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Customer> _customers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final repo = context.read<ItemRepository>();
    final list = await repo.getAllCustomers();
    if (mounted) {
      setState(() {
        _customers = list;
        _loading = false;
      });
    }
  }

  Future<void> _addOrEditCustomer([Customer? existing]) async {
    final result = await showDialog<Customer>(
      context: context,
      builder: (_) => CustomerFormDialog(customer: existing),
    );
    if (result == null || !mounted) return;

    final repo = context.read<ItemRepository>();
    if (existing == null) {
      await repo.insertCustomer(result);
    } else {
      await repo.updateCustomer(result);
    }
    _load();
  }

  Future<void> _deleteCustomer(Customer customer) async {
    if (customer.totalDebt > 0.005) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${customer.name} still owes ${AppFormatters.peso(customer.totalDebt)}. '
            'Record their payment before deleting.',
          ),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Customer?'),
        content: Text(
          'Remove ${customer.name} from the ledger? Their debt history will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade400,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<ItemRepository>().deleteCustomer(customer.id);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not delete ${customer.name}. Check their balance.'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    _load();
  }

  Future<void> _openLedger(Customer customer) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerLedgerScreen(customer: customer),
      ),
    );
    _load(); // Refresh in case payment was made.
  }

  @override
  Widget build(BuildContext context) {
    final totalOutstanding =
        _customers.fold(0.0, (sum, c) => sum + c.totalDebt);

    return Scaffold(
      appBar: AppBar(title: const Text('Customer Ledger (Utang)')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'customers_add',
        onPressed: () => _addOrEditCustomer(),
        icon: const Icon(Icons.person_add),
        label: const Text('New Customer'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Summary banner
                if (_customers.isNotEmpty)
                  Container(
                    width: double.infinity,
                    color: Colors.amber.shade700,
                    padding: const EdgeInsets.symmetric(
                        vertical: 10, horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_customers.length} Customer${_customers.length == 1 ? '' : 's'}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Total Owed: ${AppFormatters.peso(totalOutstanding)}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _customers.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.people_outline,
                                  size: 64,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant
                                      .withValues(alpha: 0.4),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'No customers yet.',
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Add a customer to track utang / store credit.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.only(bottom: 100),
                            itemCount: _customers.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final c = _customers[index];
                              return ListTile(
                                onTap: () => _openLedger(c),
                                leading: CircleAvatar(
                                  backgroundColor: c.totalDebt > 0
                                      ? Colors.red.shade100
                                      : Colors.green.shade100,
                                  child: Text(
                                    c.name.substring(0, 1).toUpperCase(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: c.totalDebt > 0
                                          ? Colors.red.shade700
                                          : Colors.green.shade700,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  c.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16),
                                ),
                                subtitle: Text(
                                  c.phone.isNotEmpty ? c.phone : 'No phone',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      AppFormatters.peso(c.totalDebt),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: c.totalDebt > 0
                                            ? Colors.red.shade600
                                            : Colors.green.shade600,
                                      ),
                                    ),
                                    Text(
                                      c.totalDebt > 0 ? 'owes' : 'clear',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                onLongPress: () async {
                                  final action =
                                      await showModalBottomSheet<String>(
                                    context: context,
                                    builder: (ctx) => Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ListTile(
                                          leading:
                                              const Icon(Icons.edit_outlined),
                                          title: const Text('Edit Customer'),
                                          onTap: () =>
                                              Navigator.of(ctx).pop('edit'),
                                        ),
                                        ListTile(
                                          leading: Icon(Icons.delete_outline,
                                              color: Colors.red.shade400),
                                          title: Text('Delete',
                                              style: TextStyle(
                                                  color: Colors.red.shade400)),
                                          onTap: () =>
                                              Navigator.of(ctx).pop('delete'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (!mounted) return;
                                  if (action == 'edit') {
                                    _addOrEditCustomer(c);
                                  }
                                  if (action == 'delete') _deleteCustomer(c);
                                },
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}
