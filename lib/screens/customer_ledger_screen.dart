import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../repositories/item_repository.dart';
import '../utils/formatters.dart';
import '../widgets/dialogs/debt_payment_dialog.dart';

/// Screen displaying the credit/utang ledger history for a single customer.
class CustomerLedgerScreen extends StatefulWidget {
  final Customer customer;

  const CustomerLedgerScreen({super.key, required this.customer});

  @override
  State<CustomerLedgerScreen> createState() => _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends State<CustomerLedgerScreen> {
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
    if (mounted) {
      setState(() {
        _logs = logs;
        _customer = updated;
        _loading = false;
      });
    }
  }

  Future<void> _recordPayment() async {
    final amountStr = await showDialog<String>(
      context: context,
      builder: (ctx) =>
          DebtPaymentDialog(maxAmount: _customer?.totalDebt ?? 0),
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
                  AppFormatters.peso(c.totalDebt),
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: c.totalDebt > 0
                        ? Colors.red.shade600
                        : Colors.green.shade600,
                  ),
                ),
                if (c.phone.isNotEmpty)
                  Text(
                    c.phone,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: isPayment
                                    ? Colors.green.shade100
                                    : Colors.red.shade100,
                                child: Icon(
                                  isPayment
                                      ? Icons.arrow_downward
                                      : Icons.arrow_upward,
                                  color: isPayment
                                      ? Colors.green.shade700
                                      : Colors.red.shade700,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                isPayment
                                    ? 'Payment Received'
                                    : 'Charged to Utang',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${AppFormatters.isoDateTime(log.date)}'
                                '${log.note != null ? '\n${log.note}' : ''}',
                              ),
                              trailing: Text(
                                '${isPayment ? '-' : '+'}${AppFormatters.peso(log.amount)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: isPayment
                                      ? Colors.green.shade600
                                      : Colors.red.shade500,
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
