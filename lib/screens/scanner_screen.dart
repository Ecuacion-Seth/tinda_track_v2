import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../models/item.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../repositories/item_repository.dart';
import '../services/receipt_printer_service.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/ai_photo_scanner.dart';
import '../widgets/empty_state.dart';
import 'add_item_screen.dart';
import 'customers_screen.dart';

enum _ScanMode { barcode, aiPhoto }

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  _ScanMode _mode = _ScanMode.barcode;

  MobileScannerController? _scannerController;
  String? _lastBarcode;
  DateTime _lastScanTime = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isProcessingScan = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _scannerController?.dispose();
    super.dispose();
  }

  MobileScannerController get scannerController {
    return _scannerController ??= MobileScannerController(
      formats: const [
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
      ],
      detectionSpeed: DetectionSpeed.noDuplicates,
      detectionTimeoutMs: 1200,
    );
  }

  // ------------------------------------------------------------------
  // Torch toggle
  // ------------------------------------------------------------------

  Future<void> _toggleTorch() async {
    await scannerController.toggleTorch();
    setState(() => _torchOn = !_torchOn);
  }

  // ------------------------------------------------------------------
  // Add to cart (single shared implementation for barcode + AI flows)
  // ------------------------------------------------------------------

  void _addToCart(Item item) {
    final messenger = ScaffoldMessenger.of(context);
    final cart = context.read<CartProvider>();

    if (item.isOutOfStock) {
      HapticFeedback.heavyImpact();
      messenger.showSnackBar(
        SnackBar(
          content: Text('${item.name} is OUT OF STOCK'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final added = cart.addItem(item);
    if (!added) {
      HapticFeedback.heavyImpact();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Only ${item.quantity} of ${item.name} in stock'),
          backgroundColor: Colors.orange.shade600,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${item.name} added to receipt'),
        duration: const Duration(milliseconds: 800),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ------------------------------------------------------------------
  // Barcode flow
  // ------------------------------------------------------------------

  Future<void> _onBarcodeDetected(BarcodeCapture capture) async {
    if (_isProcessingScan || _mode != _ScanMode.barcode) return;

    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (code == null || code.isEmpty) continue;

      // Debounce duplicate reads of the same code.
      if (code == _lastBarcode &&
          DateTime.now().difference(_lastScanTime) <
              const Duration(milliseconds: 1500)) {
        continue;
      }

      _isProcessingScan = true;
      _lastBarcode = code;
      _lastScanTime = DateTime.now();

      try {
        final repo = context.read<ItemRepository>();
        final item = await repo.getItemByBarcode(code);

        if (!mounted) return;

        if (item == null) {
          await _showUnknownBarcodeDialog(code);
        } else {
          _addToCart(item);
        }
      } finally {
        Future.delayed(const Duration(milliseconds: 600), () {
          if (mounted) _isProcessingScan = false;
        });
      }
    }
  }

  Future<void> _showUnknownBarcodeDialog(String code) async {
    HapticFeedback.heavyImpact();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Item Not Found'),
        content: Text(
          'No product is registered with barcode:\n$code\n\nWould you like to add it to inventory?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AddItemScreen(initialBarcode: code),
                ),
              );
            },
            child: const Text('Add Item'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Quick Item entry
  // ------------------------------------------------------------------

  Future<void> _openQuickItemDialog() async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _QuickItemSheet(
        onAdd: ({required String label, required double price}) {
          context.read<CartProvider>().addQuickItem(label: label, price: price);
          Navigator.of(ctx).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$label added to receipt'),
              duration: const Duration(milliseconds: 800),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------------
  // Checkout flow
  // ------------------------------------------------------------------

  Future<void> _openCheckoutSheet() async {
    HapticFeedback.selectionClick();
    final cart = context.read<CartProvider>();

    final result = await showModalBottomSheet<_CheckoutResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: cart.status != CheckoutStatus.processing,
      enableDrag: cart.status != CheckoutStatus.processing,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CheckoutSheet(cart: cart),
    );

    if (!mounted) return;

    if (result != null) {
      context.read<InventoryProvider>().refresh();
      await showDialog<void>(
        context: context,
        builder: (_) => _ReceiptDialog(result: result),
      );
    } else if (cart.status == CheckoutStatus.failure) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cart.lastError ?? 'Checkout failed.'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      cart.clear();
    }
  }

  // ------------------------------------------------------------------
  // Build
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cashier'),
        actions: [
          IconButton(
            tooltip: 'Customer Ledger (Utang)',
            icon: const Icon(Icons.people_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CustomersScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: SegmentedButton<_ScanMode>(
                segments: const [
                  ButtonSegment(
                    value: _ScanMode.barcode,
                    icon: Icon(Icons.qr_code_scanner),
                    label: Text('Barcode', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  ButtonSegment(
                    value: _ScanMode.aiPhoto,
                    icon: Icon(Icons.auto_awesome),
                    label: Text('AI Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  HapticFeedback.selectionClick();
                  final next = selection.first;
                  if (next != _mode) {
                    if (_mode == _ScanMode.barcode) {
                      _scannerController?.dispose();
                      _scannerController = null;
                      _lastBarcode = null;
                      _torchOn = false;
                    }
                    setState(() => _mode = next);
                  }
                },
              ),
            ),
            Expanded(flex: 5, child: _buildScannerArea()),
            Expanded(
              flex: 3,
              child: _ReceiptPanel(
                onCheckout: _openCheckoutSheet,
                onQuickItem: _openQuickItemDialog,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScannerArea() {
    switch (_mode) {
      case _ScanMode.barcode:
        return LayoutBuilder(
          builder: (context, constraints) {
            final scanWindow = Rect.fromCenter(
              center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
              width: 250,
              height: 150,
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  key: ValueKey(_mode),
                  controller: scannerController,
                  scanWindow: scanWindow,
                  onDetect: _onBarcodeDetected,
                ),
                // Viewfinder HUD frame
                Align(
                  alignment: Alignment.center,
                  child: Container(
                    width: 250,
                    height: 150,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.amber, width: 3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                // Corner brackets for better visual framing
                const Align(
                  alignment: Alignment.center,
                  child: _ViewfinderCorners(),
                ),
                // Torch toggle
                Positioned(
                  top: 12,
                  right: 12,
                  child: Material(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(24),
                    child: IconButton(
                      tooltip: _torchOn ? 'Turn Off Flashlight' : 'Turn On Flashlight',
                      icon: Icon(
                        _torchOn ? Icons.flashlight_on : Icons.flashlight_off,
                        color: _torchOn ? Colors.amber : Colors.white,
                      ),
                      onPressed: _toggleTorch,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      case _ScanMode.aiPhoto:
        return const AiPhotoScanner(key: ValueKey(_ScanMode.aiPhoto));
    }
  }
}

/// Animated corner bracket overlay for the viewfinder.
class _ViewfinderCorners extends StatelessWidget {
  const _ViewfinderCorners();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      height: 150,
      child: CustomPaint(painter: _CornerPainter()),
    );
  }
}

class _CornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.amberAccent
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 20.0;
    final w = size.width;
    final h = size.height;
    // Top-left
    canvas.drawLine(Offset(0, len), const Offset(0, 0), paint);
    canvas.drawLine(const Offset(0, 0), Offset(len, 0), paint);
    // Top-right
    canvas.drawLine(Offset(w - len, 0), Offset(w, 0), paint);
    canvas.drawLine(Offset(w, 0), Offset(w, len), paint);
    // Bottom-left
    canvas.drawLine(Offset(0, h - len), Offset(0, h), paint);
    canvas.drawLine(Offset(0, h), Offset(len, h), paint);
    // Bottom-right
    canvas.drawLine(Offset(w - len, h), Offset(w, h), paint);
    canvas.drawLine(Offset(w, h), Offset(w, h - len), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ------------------------------------------------------------------
// Receipt Panel
// ------------------------------------------------------------------

class _ReceiptPanel extends StatelessWidget {
  final VoidCallback onCheckout;
  final VoidCallback onQuickItem;

  const _ReceiptPanel({required this.onCheckout, required this.onQuickItem});

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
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
                    foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onQuickItem,
                  icon: const Icon(Icons.add_shopping_cart, size: 18),
                  label: const Text('Quick Item', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          Expanded(
            child: cart.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    headline: 'No items yet',
                    hint: 'Scan a barcode or point the camera at products to start.',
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
                              ? Colors.orange.shade100
                              : Colors.teal.shade100,
                          child: Text(
                            '${line.quantity}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        title: Text(
                          line.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                        ),
                        subtitle: Text(
                          '${currency.format(line.unitPrice)} each${line.isQuick ? ' • Quick Item' : ''}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: line.quantity <= 1 ? 'Remove line' : 'Decrease quantity',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                line.quantity <= 1 ? Icons.delete_outline : Icons.remove_circle_outline,
                                color: line.quantity <= 1 ? Colors.red.shade400 : Colors.red.shade300,
                              ),
                              onPressed: () => cart.setQuantity(line.key, line.quantity - 1),
                            ),
                            Text(
                              currency.format(line.totalPrice),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            IconButton(
                              tooltip: line.isQuick
                                  ? 'Increase quantity'
                                  : 'Increase quantity (max ${line.item?.quantity})',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.add_circle_outline,
                                color: (!line.isQuick && line.quantity >= (line.item?.quantity ?? 0))
                                    ? Colors.grey
                                    : Colors.green.shade600,
                              ),
                              onPressed: (!line.isQuick && line.quantity >= (line.item?.quantity ?? 0))
                                  ? null
                                  : () => cart.setQuantity(line.key, line.quantity + 1),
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
                          'Subtotal: ${currency.format(cart.subtotal)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        currency.format(cart.total),
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Colors.green.shade700,
                        ),
                      ),
                      if (cart.discountAmount > 0)
                        Text(
                          'Discount: -${currency.format(cart.discountAmount)}',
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

// ------------------------------------------------------------------
// Quick Item bottom sheet
// ------------------------------------------------------------------

class _QuickItemSheet extends StatefulWidget {
  final void Function({required String label, required double price}) onAdd;

  const _QuickItemSheet({required this.onAdd});

  @override
  State<_QuickItemSheet> createState() => _QuickItemSheetState();
}

class _QuickItemSheetState extends State<_QuickItemSheet> {
  final _labelController = TextEditingController();
  final _priceController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _labelController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Quick Item Sale',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'For unbarcoded or loose items not in inventory.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _labelController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Item Description',
                hintText: 'e.g. Ice Candy, Eggs x6, Garlic',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a description' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(
                labelText: 'Price (₱)',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final p = double.tryParse(v ?? '');
                if (p == null || p <= 0) return 'Enter a valid price';
                return null;
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    widget.onAdd(
                      label: _labelController.text.trim(),
                      price: double.parse(_priceController.text.trim()),
                    );
                  }
                },
                icon: const Icon(Icons.add_shopping_cart),
                label: const Text('ADD TO RECEIPT'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------
// Checkout sheet with peso quick-cash buttons + utang option
// ------------------------------------------------------------------

class _CheckoutResult {
  final double cashReceived;
  final double change;
  final String transactionId;
  final List<ReceiptLine> items;
  final double subtotal;
  final double discountAmount;
  final String discountLabel;
  final double total;
  final bool isUtang;

  const _CheckoutResult({
    required this.cashReceived,
    required this.change,
    required this.transactionId,
    required this.items,
    required this.subtotal,
    required this.discountAmount,
    required this.discountLabel,
    required this.total,
    this.isUtang = false,
  });
}

class _CheckoutSheet extends StatefulWidget {
  final CartProvider cart;

  const _CheckoutSheet({required this.cart});

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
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
      final txId = cart.lastTransactionId ?? 'TX-${DateTime.now().millisecondsSinceEpoch}';
      Navigator.of(context).pop(
        _CheckoutResult(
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
      builder: (_) => _CustomerPickerSheet(totalAmount: total),
    );
    if (customerId == null || !mounted) return;

    setState(() => _isProcessing = true);
    final success = await cart.checkout();
    if (!mounted) return;

    if (success) {
      final txId = cart.lastTransactionId ?? 'TX-${DateTime.now().millisecondsSinceEpoch}';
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
          _CheckoutResult(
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
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final total = widget.cart.total;
    final cash = double.tryParse(_cashController.text) ?? 0;
    final change = cash - total;
    final sufficient = cash >= total;

    return Padding(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 20,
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
              color: Colors.teal.shade50,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                const Text(
                  'TOTAL DUE',
                  style: TextStyle(fontSize: 15, letterSpacing: 1.5),
                ),
                if (widget.cart.discountAmount > 0)
                  Text(
                    'Subtotal: ${currency.format(widget.cart.subtotal)}',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                Text(
                  currency.format(total),
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: Colors.teal.shade700,
                  ),
                ),
                if (widget.cart.discountAmount > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Saved ${currency.format(widget.cart.discountAmount)} (${widget.cart.discountInfo.label})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade900,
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
                  selected: widget.cart.discountInfo.type == CartDiscountType.none,
                  onSelected: (selected) {
                    if (selected) setState(() => widget.cart.clearDiscount());
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.elderly, size: 18),
                  label: const Text('Senior / PWD (20%)'),
                  selected: widget.cart.discountInfo.type == CartDiscountType.seniorPwd,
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
                  selected: widget.cart.discountInfo.type == CartDiscountType.percentage &&
                      widget.cart.discountInfo.value == 10.0,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => widget.cart.applyPercentageDiscount(10.0));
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
                  selected: widget.cart.discountInfo.type == CartDiscountType.customFixed,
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
                _DenomButton(
                  label: 'Exact',
                  onTap: () => _setCash(total),
                  color: Colors.teal,
                ),
                for (final d in _denominations)
                  if (d >= total * 0.9)
                    _DenomButton(
                      label: '₱${d.toStringAsFixed(0)}',
                      onTap: () => _setCash(d),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Change: ${currency.format(change)}',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: !sufficient
                  ? Colors.red.shade400
                  : change > 0
                  ? Colors.blue.shade600
                  : Colors.grey,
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
                      width: 22, height: 22,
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

/// Dialog presenting printable plain text / ESC/POS thermal receipt.
class _ReceiptDialog extends StatelessWidget {
  final _CheckoutResult result;

  const _ReceiptDialog({required this.result});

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
          Icon(Icons.receipt_long, color: Colors.teal.shade700),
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
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: SelectableText(
                  receiptText,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.3,
                    color: Colors.black87,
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
                            subject: 'TindaTrack Receipt #${result.transactionId.length > 8 ? result.transactionId.substring(0, 8) : result.transactionId}',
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
                      content: Text('Generated ${bytes.length} ESC/POS bytes ready for 58mm/80mm thermal mini-printer.'),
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

class _DenomButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _DenomButton({required this.label, required this.onTap, this.color});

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

// ------------------------------------------------------------------
// Customer picker for utang charges
// ------------------------------------------------------------------

class _CustomerPickerSheet extends StatelessWidget {
  final double totalAmount;

  const _CustomerPickerSheet({required this.totalAmount});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (ctx, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Select Customer for Utang',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'New Customer',
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CustomersScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _CustomerList(
              scrollController: scrollController,
              onSelect: (customerId) => Navigator.of(context).pop(customerId),
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerList extends StatefulWidget {
  final ScrollController scrollController;
  final void Function(String customerId) onSelect;

  const _CustomerList({
    required this.scrollController,
    required this.onSelect,
  });

  @override
  State<_CustomerList> createState() => _CustomerListState();
}

class _CustomerListState extends State<_CustomerList> {
  List<Map<String, dynamic>> _customers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<ItemRepository>();
    final list = await repo.getAllCustomers();
    if (mounted) {
      setState(() {
        _customers = list.map((c) => {'id': c.id, 'name': c.name, 'debt': c.totalDebt}).toList();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_customers.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No customers yet. Add one in the Customer Ledger.'),
        ),
      );
    }
    return ListView.separated(
      controller: widget.scrollController,
      itemCount: _customers.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final c = _customers[index];
        final debt = (c['debt'] as num).toDouble();
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            child: Text(
              (c['name'] as String).substring(0, 1).toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          title: Text(c['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            debt > 0 ? 'Current utang: ${currency.format(debt)}' : 'No outstanding balance',
            style: TextStyle(color: debt > 0 ? Colors.red.shade400 : Colors.green.shade600),
          ),
          onTap: () => widget.onSelect(c['id'] as String),
        );
      },
    );
  }
}
