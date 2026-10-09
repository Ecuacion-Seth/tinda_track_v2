import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/checkout_result.dart';
import '../../services/receipt_printer_service.dart';

/// Dialog presenting a printable plain text and ESC/POS thermal receipt.
class ReceiptDialog extends StatelessWidget {
  final CheckoutResult result;

  const ReceiptDialog({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final receiptText = ReceiptPrinterService.buildReceiptText(
      transactionId: result.transactionId,
      items: result.items,
      subtotal: result.subtotal,
      discountAmount: result.discountAmount,
      discountLabel: result.discountLabel,
      total: result.total,
      cashReceived: result.isUtang ? null : result.cashReceived,
      change: result.isUtang ? null : result.change,
    );

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.receipt_long, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          const Text('Sale Receipt'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: SelectableText(
                  receiptText,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.3,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.share, size: 18),
                      label: const Text('Share Receipt'),
                      onPressed: () {
                        SharePlus.instance.share(
                          ShareParams(
                            text: receiptText,
                            subject:
                                'TindaTrack Receipt #${result.transactionId.length > 8 ? result.transactionId.substring(0, 8) : result.transactionId}',
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: receiptText));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Receipt copied to clipboard!'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.print, size: 18),
                label: const Text('Thermal Print (ESC/POS)'),
                onPressed: () {
                  final bytes = ReceiptPrinterService.buildEscPosBytes(
                    transactionId: result.transactionId,
                    items: result.items,
                    subtotal: result.subtotal,
                    discountAmount: result.discountAmount,
                    discountLabel: result.discountLabel,
                    total: result.total,
                    cashReceived: result.isUtang ? null : result.cashReceived,
                    change: result.isUtang ? null : result.change,
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Generated ${bytes.length} ESC/POS bytes ready for 58mm/80mm thermal mini-printer.',
                      ),
                      backgroundColor: Colors.teal.shade800,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
