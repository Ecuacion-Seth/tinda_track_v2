import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/checkout_result.dart';
import '../../providers/cart_provider.dart';
import '../../repositories/item_repository.dart';
import '../../services/receipt_printer_service.dart';
import '../../utils/formatters.dart';
import 'customer_picker_sheet.dart';

/// Modal bottom sheet for cashier checkout with peso quick-cash buttons,
/// Senior/PWD and promo discount toggles, and Utang charging.
class CheckoutSheet extends StatefulWidget {
  final CartProvider cart;

  const CheckoutSheet({super.key, required this.cart});

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  final _cashController = TextEditingController();
  bool _isProcessing = false;

  static const _denominations = [20.0, 50.0, 100.0, 200.0, 500.0, 1000.0];

  @override
  void dispose() {
    _cashController.dispose();
    super.dispose();
  }

  void _setCash(double amount) {
    setState(() => _cashController.text = amount.toStringAsFixed(0));
  }

  Future<double?> _showCustomDiscountDialog() async {
    final controller = TextEditingController();
    return showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom Discount (₱)'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          decoration: const InputDecoration(
            labelText: 'Discount amount in Pesos (₱)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(controller.text.trim());
              Navigator.of(ctx).pop(val);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSale() async {
    final cart = widget.cart;
    final total = cart.total;
    final cash = double.tryParse(_cashController.text) ?? total;
    final change = (cash - total).clamp(0.0, double.infinity);
    final items = cart.lines
        .map((l) => ReceiptLine(
              name: l.displayName,
              quantity: l.quantity,
              unitPrice: l.unitPrice,
              totalPrice: l.totalPrice,
            ))
        .toList();
    final subtotal = cart.subtotal;
    final discountAmount = cart.discountAmount;
    final discountLabel = cart.discountInfo.label;

    setState(() => _isProcessing = true);
    final success = await cart.checkout();
    if (mounted && success) {
      final txId = cart.lastTransactionId ??
          'TX-${DateTime.now().millisecondsSinceEpoch}';
      Navigator.of(context).pop(
        CheckoutResult(
          cashReceived: cash,
          change: change,
          transactionId: txId,
          items: items,
          subtotal: subtotal,
          discountAmount: discountAmount,
          discountLabel: discountLabel,
          total: total,
          isUtang: false,
        ),
      );
    } else if (mounted) {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _chargeToUtang() async {
    final cart = widget.cart;
    final total = cart.total;
    final items = cart.lines
        .map((l) => ReceiptLine(
              name: l.displayName,
              quantity: l.quantity,
              unitPrice: l.unitPrice,
              totalPrice: l.totalPrice,
            ))
        .toList();
    final subtotal = cart.subtotal;
    final discountAmount = cart.discountAmount;
    final discountLabel = cart.discountInfo.label;

    // Pick a customer from the ledger.
    final customerId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CustomerPickerSheet(totalAmount: total),
    );
    if (customerId == null || !mounted) return;

    setState(() => _isProcessing = true);
    final success = await cart.checkout();
    if (!mounted) return;

    if (success) {
      final txId = cart.lastTransactionId ??
          'TX-${DateTime.now().millisecondsSinceEpoch}';
      // Record the debt against the chosen customer.
      final repo = context.read<ItemRepository>();
      await repo.recordDebtTransaction(
        customerId: customerId,
        amount: total,
        type: 'charge',
        transactionId: txId,
        note: 'POS Checkout (Utang)',
      );
      if (mounted) {
        Navigator.of(context).pop(
          CheckoutResult(
            cashReceived: 0.0,
            change: 0.0,
            transactionId: txId,
            items: items,
            subtotal: subtotal,
            discountAmount: discountAmount,
            discountLabel: discountLabel,
            total: total,
            isUtang: true,
          ),
        );
      }
    } else {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.cart.total;
    final cash = double.tryParse(_cashController.text) ?? 0;
    final change = cash - total;
    final sufficient = cash >= total;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Text(
                  'TOTAL DUE',
                  style: TextStyle(
                    fontSize: 15,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                if (widget.cart.discountAmount > 0)
                  Text(
                    'Subtotal: ${AppFormatters.peso(widget.cart.subtotal)}',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context)
                          .colorScheme
                          .onPrimaryContainer
                          .withValues(alpha: 0.7),
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                Text(
                  AppFormatters.peso(total),
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                if (widget.cart.discountAmount > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Saved ${AppFormatters.peso(widget.cart.discountAmount)} (${widget.cart.discountInfo.label})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color:
                            Theme.of(context).colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Discounts selector chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('No Discount'),
                  selected:
                      widget.cart.discountInfo.type == CartDiscountType.none,
                  onSelected: (selected) {
                    if (selected) setState(() => widget.cart.clearDiscount());
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.elderly, size: 18),
                  label: const Text('Senior / PWD (20%)'),
                  selected: widget.cart.discountInfo.type ==
                      CartDiscountType.seniorPwd,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => widget.cart.applySeniorPwdDiscount());
                    } else {
                      setState(() => widget.cart.clearDiscount());
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.percent, size: 18),
                  label: const Text('10% Off'),
                  selected: widget.cart.discountInfo.type ==
                          CartDiscountType.percentage &&
                      widget.cart.discountInfo.value == 10.0,
                  onSelected: (selected) {
                    if (selected) {
                      setState(
                          () => widget.cart.applyPercentageDiscount(10.0));
                    } else {
                      setState(() => widget.cart.clearDiscount());
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.edit, size: 18),
                  label: Text(
                    widget.cart.discountInfo.type == CartDiscountType.customFixed
                        ? 'Custom (₱${widget.cart.discountInfo.value.toStringAsFixed(0)})'
                        : 'Custom ₱',
                  ),
                  selected: widget.cart.discountInfo.type ==
                      CartDiscountType.customFixed,
                  onSelected: (selected) async {
                    if (selected) {
                      final custom = await _showCustomDiscountDialog();
                      if (custom != null && mounted) {
                        setState(() => widget.cart.setDiscount(custom));
                      }
                    } else {
                      setState(() => widget.cart.clearDiscount());
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            controller: _cashController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            decoration: const InputDecoration(
              labelText: 'Cash Received (₱)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          // Quick peso denomination buttons
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                DenomButton(
                  label: 'Exact',
                  onTap: () => _setCash(total),
                  color: Theme.of(context).colorScheme.primary,
                ),
                for (final d in _denominations)
                  if (d >= total)
                    DenomButton(
                      label: '₱${d.toStringAsFixed(0)}',
                      onTap: () => _setCash(d),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Change: ${AppFormatters.peso(change)}',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: !sufficient
                  ? Colors.red.shade400
                  : change > 0
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 58,
            child: FilledButton.icon(
              onPressed: sufficient && !_isProcessing ? _confirmSale : null,
              icon: _isProcessing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: Text(_isProcessing ? 'PROCESSING...' : 'CONFIRM SALE'),
            ),
          ),
          const SizedBox(height: 10),
          // Utang / Credit option
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _isProcessing ? null : _chargeToUtang,
              icon: const Icon(Icons.people_outline),
              label: const Text('CHARGE TO UTANG'),
            ),
          ),
        ],
      ),
    );
  }
}

class DenomButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const DenomButton({
    super.key,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilledButton.tonal(
        style: FilledButton.styleFrom(
          minimumSize: const Size(60, 38),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: color?.withValues(alpha: 0.15),
          foregroundColor: color ?? Colors.amber.shade800,
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
        onPressed: onTap,
        child: Text(label),
      ),
    );
  }
}
