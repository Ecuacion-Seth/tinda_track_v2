import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/transaction.dart';
import '../providers/inventory_provider.dart';
import '../providers/transactions_provider.dart';
import '../repositories/sales_repository.dart';
import '../widgets/empty_state.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  @override
  void initState() {
    super.initState();
    // Refresh once the widget tree is built; provider reads need context.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    await context.read<TransactionsProvider>().refresh();
  }

  Future<void> _voidTransaction(TransactionSummary transaction) async {
    HapticFeedback.heavyImpact();
    final transactions = context.read<TransactionsProvider>();
    final inventory = context.read<InventoryProvider>();
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Void This Sale?'),
        content: Text(
          'Receipt from ${DateFormat('MMM d, h:mm a').format(transaction.soldAt)}\n'
          '${transaction.lineCount} item(s) - \u20B1${transaction.total.toStringAsFixed(2)}\n\n'
          'Stock will be returned to inventory and the sale excluded from reports. '
          'This keeps an audit trail.',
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
            child: const Text('VOID SALE'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final success = await transactions.voidTransaction(
      transaction.transactionId,
    );
    if (!context.mounted) return;

    if (success) {
      await inventory.refresh();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Sale voided. Stock restored.'),
          backgroundColor: Colors.orange.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Could not void that sale.'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionsProvider>();

    Widget body;
    if (provider.isLoading && provider.transactions.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (provider.error != null && provider.transactions.isEmpty) {
      body = EmptyState(
        icon: Icons.cloud_off,
        headline: 'Could not load sales',
        hint: 'Pull down to retry.',
      );
    } else if (provider.transactions.isEmpty) {
      body = const EmptyState(
        icon: Icons.receipt_long_outlined,
        headline: 'No sales yet',
        hint: 'Completed checkouts will appear here as receipts.',
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(10),
          itemCount: provider.transactions.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (context, index) {
            final transaction = provider.transactions[index];
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: TransactionTile(
                transaction: transaction,
                onVoid: () => _voidTransaction(transaction),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Sales History')),
      body: body,
    );
  }
}

class TransactionTile extends StatelessWidget {
  final TransactionSummary transaction;
  final VoidCallback onVoid;

  const TransactionTile({
    super.key,
    required this.transaction,
    required this.onVoid,
  });

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '\u20B1', decimalDigits: 2);
    final repo = context.read<SalesRepository>();

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        title: Text(
          DateFormat('EEE, MMM d - h:mm a').format(transaction.soldAt),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${transaction.lineCount} line(s)',
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              currency.format(transaction.total),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
        children: [
          FutureBuilder<List<TransactionLine>>(
            future: repo.getTransactionLines(transaction.transactionId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }
              final lines = snapshot.data ?? const <TransactionLine>[];
              return Column(
                children: [
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'x${line.quantity}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              line.itemName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                          Text(
                            currency.format(line.totalPrice),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade400,
                        side: BorderSide(color: Colors.red.shade300),
                      ),
                      onPressed: onVoid,
                      icon: const Icon(Icons.undo),
                      label: const Text('VOID THIS SALE'),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
