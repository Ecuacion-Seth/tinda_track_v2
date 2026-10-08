import 'package:flutter/material.dart';

import '../models/item.dart';
import '../widgets/ai_photo_scanner.dart';

/// Full-screen camera interface for restock operations.
///
/// Can operate in two modes:
/// 1. General inventory restock: scans products, matches them against the
///    catalog, and increments stock with audit trail logs.
/// 2. Specific item count: counts physical instances of [targetItem]
///    using spatial object detection.
class RestockScanScreen extends StatelessWidget {
  final Item? targetItem;
  final void Function(Item item, int quantity)? onRestock;

  const RestockScanScreen({
    super.key,
    this.targetItem,
    this.onRestock,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.8),
        foregroundColor: Colors.white,
        title: Text(
          targetItem != null
              ? 'Count: ${targetItem!.name}'
              : 'Scan to Restock',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: SafeArea(
        child: AiPhotoScanner(
          mode: AiPhotoScanMode.restock,
          targetItem: targetItem,
          onRestock: onRestock,
        ),
      ),
    );
  }
}
