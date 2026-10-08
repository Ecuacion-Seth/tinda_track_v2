import 'package:flutter/material.dart';

import '../models/item.dart';

class LowStockBadge extends StatelessWidget {
  final Item item;

  const LowStockBadge({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    if (!item.isLowStock) return const SizedBox.shrink();
    final text = item.isOutOfStock
        ? 'OUT OF STOCK'
        : 'Low Stock (${item.quantity} left)';
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.red.shade400),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.warning_amber_rounded,
              size: 16, color: Colors.red.shade400),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.red.shade400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
