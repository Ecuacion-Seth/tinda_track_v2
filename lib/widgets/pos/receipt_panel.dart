import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/cart_provider.dart';
import '../../utils/formatters.dart';
import '../empty_state.dart';

/// POS Receipt panel displaying current checkout lines, quantity adjusters, and total.
class ReceiptPanel extends StatelessWidget {
  final VoidCallback onCheckout;
  final VoidCallback onQuickItem;

  const ReceiptPanel({
    super.key,
    required this.onCheckout,
    required this.onQuickItem,
  });

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();

    return Card(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: Theme.of(context).colorScheme.primaryContainer,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'RECEIPT (${cart.itemCount} item${cart.itemCount == 1 ? '' : 's'})',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                // Quick Item button in header
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor:
                        Theme.of(context).colorScheme.onPrimaryContainer,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onQuickItem,
                  icon: const Icon(Icons.add_shopping_cart, size: 18),
                  label: const Text(
                    'Quick Item',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: cart.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    headline: 'No items yet',
                    hint:
                        'Scan a barcode or point the camera at products to start.',
                  )
                : ListView.separated(
                    itemCount: cart.lines.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final line = cart.lines[index];
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: line.isQuick
                              ? Theme.of(context).colorScheme.tertiaryContainer
                              : Theme.of(context).colorScheme.secondaryContainer,
                          child: Text(
                            '${line.quantity}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: line.isQuick
                                  ? Theme.of(context)
                                      .colorScheme
                                      .onTertiaryContainer
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSecondaryContainer,
                            ),
                          ),
                        ),
                        title: Text(
                          line.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        subtitle: Text(
                          '${AppFormatters.peso(line.unitPrice)} each${line.isQuick ? ' • Quick Item' : ''}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: line.quantity <= 1
                                  ? 'Remove line'
                                  : 'Decrease quantity',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                line.quantity <= 1
                                    ? Icons.delete_outline
                                    : Icons.remove_circle_outline,
                                color: line.quantity <= 1
                                    ? Colors.red.shade400
                                    : Colors.red.shade300,
                              ),
                              onPressed: () =>
                                  cart.setQuantity(line.key, line.quantity - 1),
                            ),
                            Text(
                              AppFormatters.peso(line.totalPrice),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            IconButton(
                              tooltip: line.isQuick
                                  ? 'Increase quantity'
                                  : 'Increase quantity (max ${line.item?.quantity})',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.add_circle_outline,
                                color: (!line.isQuick &&
                                        line.quantity >=
                                            (line.item?.quantity ?? 0))
                                    ? Colors.grey
                                    : Colors.green.shade600,
                              ),
                              onPressed: (!line.isQuick &&
                                      line.quantity >=
                                          (line.item?.quantity ?? 0))
                                  ? null
                                  : () => cart.setQuantity(
                                      line.key, line.quantity + 1),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (cart.discountAmount > 0)
                        Text(
                          'Subtotal: ${AppFormatters.peso(cart.subtotal)}',
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        AppFormatters.peso(cart.total),
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Colors.green.shade700,
                        ),
                      ),
                      if (cart.discountAmount > 0)
                        Text(
                          'Discount: -${AppFormatters.peso(cart.discountAmount)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.red.shade400,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: cart.isEmpty ? null : onCheckout,
                    icon: const Icon(Icons.point_of_sale),
                    label: const Text('CHECKOUT'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
