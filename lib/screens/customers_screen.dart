import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/customer.dart';
import '../repositories/item_repository.dart';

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
    if (mounted) setState(() { _customers = list; _loading = false; });
  }

  Future<void> _addOrEditCustomer([Customer? existing]) async {
    final result = await showDialog<Customer>(
      context: context,
      builder: (_) => _CustomerDialog(customer: existing),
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
    await context.read<ItemRepository>().deleteCustomer(customer.id);
    _load();
  }

  Future<void> _openLedger(Customer customer) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _CustomerLedgerScreen(customer: customer),
      ),
    );
    _load(); // Refresh in case payment was made.
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final totalOutstanding = _customers.fold(0.0, (sum, c) => sum + c.totalDebt);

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
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_customers.length} Customer${_customers.length == 1 ? '' : 's'}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Total Owed: ${currency.format(totalOutstanding)}',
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
                                  color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'No customers yet.',
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Add a customer to track utang / store credit.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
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
                            separatorBuilder: (_, _) => const Divider(height: 1),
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
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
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
                                      currency.format(c.totalDebt),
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
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                onLongPress: () async {
                                  final action = await showModalBottomSheet<String>(
                                    context: context,
                                    builder: (ctx) => Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ListTile(
                                          leading: const Icon(Icons.edit_outlined),
                                          title: const Text('Edit Customer'),
                                          onTap: () => Navigator.of(ctx).pop('edit'),
                                        ),
                                        ListTile(
                                          leading: Icon(Icons.delete_outline, color: Colors.red.shade400),
                                          title: Text('Delete', style: TextStyle(color: Colors.red.shade400)),
                                          onTap: () => Navigator.of(ctx).pop('delete'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (!mounted) return;
                                  if (action == 'edit') _addOrEditCustomer(c);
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

// ------------------------------------------------------------------
// Add / Edit customer dialog
// ------------------------------------------------------------------

class _CustomerDialog extends StatefulWidget {
  final Customer? customer;

  const _CustomerDialog({this.customer});

  @override
  State<_CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<_CustomerDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.customer?.name ?? '');
    _phoneCtrl = TextEditingController(text: widget.customer?.phone ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.customer != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Customer' : 'New Customer'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Customer Name',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Name is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                border: OutlineInputBorder(),
              ),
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
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              final now = DateTime.now().toIso8601String();
              Navigator.of(context).pop(
                Customer(
                  id: widget.customer?.id ?? const Uuid().v4(),
                  name: _nameCtrl.text.trim(),
                  phone: _phoneCtrl.text.trim(),
                  totalDebt: widget.customer?.totalDebt ?? 0.0,
                  createdAt: widget.customer?.createdAt ?? now,
                ),
              );
            }
          },
          child: Text(isEdit ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}



// ------------------------------------------------------------------
// Individual customer ledger screen
// ------------------------------------------------------------------

class _CustomerLedgerScreen extends StatefulWidget {
  final Customer customer;

  const _CustomerLedgerScreen({required this.customer});

  @override
  State<_CustomerLedgerScreen> createState() => _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends State<_CustomerLedgerScreen> {
  List<DebtLog> _logs = [];
  Customer? _customer;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final repo = context.read<ItemRepository>();
    final logs = await repo.getDebtLogs(widget.customer.id);
    final customers = await repo.getAllCustomers();
    final updated = customers.firstWhere(
      (c) => c.id == widget.customer.id,
      orElse: () => widget.customer,
    );
    if (mounted) setState(() { _logs = logs; _customer = updated; _loading = false; });
  }

  Future<void> _recordPayment() async {
    final amountStr = await showDialog<String>(
      context: context,
      builder: (ctx) => _PaymentDialog(maxAmount: _customer?.totalDebt ?? 0),
    );
    if (amountStr == null || !mounted) return;
    final amount = double.tryParse(amountStr);
    if (amount == null || amount <= 0) return;

    await context.read<ItemRepository>().recordDebtTransaction(
      customerId: widget.customer.id,
      amount: amount,
      type: 'payment',
      note: 'Manual payment',
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final c = _customer ?? widget.customer;

    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      floatingActionButton: c.totalDebt > 0
          ? FloatingActionButton.extended(
              heroTag: 'payment_fab',
              onPressed: _recordPayment,
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Record Payment'),
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
            )
          : null,
      body: Column(
        children: [
          // Balance card
          Container(
            width: double.infinity,
            color: c.totalDebt > 0 ? Colors.red.shade50 : Colors.green.shade50,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  'Outstanding Balance',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  currency.format(c.totalDebt),
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: c.totalDebt > 0 ? Colors.red.shade600 : Colors.green.shade600,
                  ),
                ),
                if (c.phone.isNotEmpty)
                  Text(
                    c.phone,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          // Transaction log
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _logs.isEmpty
                ? const Center(child: Text('No transactions yet.'))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 100),
                      itemCount: _logs.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final log = _logs[index];
                        final isPayment = log.type == DebtLogType.payment;
                        final date = DateTime.tryParse(log.date) ?? DateTime.now();
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isPayment
                                ? Colors.green.shade100
                                : Colors.red.shade100,
                            child: Icon(
                              isPayment ? Icons.arrow_downward : Icons.arrow_upward,
                              color: isPayment ? Colors.green.shade700 : Colors.red.shade700,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            isPayment ? 'Payment Received' : 'Charged to Utang',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${DateFormat('MMM d, yyyy  h:mm a').format(date)}'
                            '${log.note != null ? '\n${log.note}' : ''}',
                          ),
                          trailing: Text(
                            '${isPayment ? '-' : '+'}${currency.format(log.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              color: isPayment ? Colors.green.shade600 : Colors.red.shade500,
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
}

class _PaymentDialog extends StatefulWidget {
  final double maxAmount;

  const _PaymentDialog({required this.maxAmount});

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _ctrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    return AlertDialog(
      title: const Text('Record Payment'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Max: ${currency.format(widget.maxAmount)}',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount Paid (₱)',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final a = double.tryParse(v ?? '');
                if (a == null || a <= 0) return 'Enter a valid amount';
                if (a > widget.maxAmount) return 'Exceeds outstanding balance';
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
          onPressed: () {
            if (_formKey.currentState!.validate()) Navigator.of(context).pop(_ctrl.text.trim());
          },
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
