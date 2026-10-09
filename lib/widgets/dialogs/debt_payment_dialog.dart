import 'package:flutter/material.dart';

import '../../utils/formatters.dart';
import '../../utils/validators.dart';

/// Dialog to record a debt settlement payment against a customer's utang balance.
class DebtPaymentDialog extends StatefulWidget {
  final double maxAmount;

  const DebtPaymentDialog({super.key, required this.maxAmount});

  @override
  State<DebtPaymentDialog> createState() => _DebtPaymentDialogState();
}

class _DebtPaymentDialogState extends State<DebtPaymentDialog> {
  final _ctrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record Payment'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Max: ${AppFormatters.peso(widget.maxAmount)}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _ctrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount Paid (₱)',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final positiveErr = AppValidators.positiveNumber(v);
                if (positiveErr != null) return positiveErr;
                final a = double.tryParse(v ?? '') ?? 0.0;
                if (a > widget.maxAmount) {
                  return 'Exceeds outstanding balance';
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
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(_ctrl.text.trim());
            }
          },
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
