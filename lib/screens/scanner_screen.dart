import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../models/checkout_result.dart';
import '../models/item.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../repositories/item_repository.dart';
import '../utils/camera_handoff.dart';
import '../widgets/ai_photo_scanner.dart';
import '../widgets/dialogs/receipt_dialog.dart';
import '../widgets/pos/receipt_panel.dart';
import '../widgets/scanner/viewfinder_corners.dart';
import '../widgets/sheets/checkout_sheet.dart';
import '../widgets/sheets/quick_item_sheet.dart';
import 'add_item_screen.dart';
import 'customers_screen.dart';

enum _ScanMode { barcode, aiPhoto }

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, this.isActive = true});

  /// Whether the Cashier tab is the one on screen. The tabs live in an
  /// IndexedStack, so this screen stays mounted in the background; the camera
  /// is only held while it is active.
  final bool isActive;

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

  /// True until the AI photo scanner (or another screen's camera) has
  /// released the camera, so the barcode scanner doesn't start on a busy one.
  bool _waitingForCamera = true;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _openBarcodeCameraWhenFree();
  }

  @override
  void didUpdateWidget(ScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) return;
    // Left the tab: free the camera (the AI scanner is unmounted by build).
    // Came back: reopen it once whatever else used it has let go.
    _releaseBarcodeCamera();
    _torchOn = false;
    _waitingForCamera = true;
    if (widget.isActive) _openBarcodeCameraWhenFree();
  }

  @override
  void dispose() {
    _releaseBarcodeCamera();
    super.dispose();
  }

  /// Closes the barcode camera and tells [CameraHandoff] when it is free.
  void _releaseBarcodeCamera() {
    final controller = _scannerController;
    _scannerController = null;
    if (controller != null) CameraHandoff.registerRelease(controller.dispose());
  }

  /// Shows the barcode scanner once the camera is free. Waits until after
  /// the current frame, because the AI scanner registers its release when it
  /// is disposed, which happens while that frame is finalized.
  void _openBarcodeCameraWhenFree() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await CameraHandoff.waitForRelease();
      if (mounted && widget.isActive && _mode == _ScanMode.barcode) {
        setState(() => _waitingForCamera = false);
      }
    });
  }

  void _retryBarcodeCamera() {
    _releaseBarcodeCamera();
    setState(() {
      _waitingForCamera = true;
      _torchOn = false;
    });
    _openBarcodeCameraWhenFree();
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
      builder: (ctx) => QuickItemSheet(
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

    final result = await showModalBottomSheet<CheckoutResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: cart.status != CheckoutStatus.processing,
      enableDrag: cart.status != CheckoutStatus.processing,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CheckoutSheet(cart: cart),
    );

    if (!mounted) return;

    if (result != null) {
      context.read<InventoryProvider>().refresh();
      await showDialog<void>(
        context: context,
        builder: (_) => ReceiptDialog(result: result),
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
                    label: Text('Barcode',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  ButtonSegment(
                    value: _ScanMode.aiPhoto,
                    icon: Icon(Icons.auto_awesome),
                    label: Text('AI Photo',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  HapticFeedback.selectionClick();
                  final next = selection.first;
                  if (next != _mode) {
                    if (_mode == _ScanMode.barcode) {
                      _releaseBarcodeCamera();
                      _lastBarcode = null;
                      _torchOn = false;
                    }
                    setState(() {
                      _mode = next;
                      _waitingForCamera = next == _ScanMode.barcode;
                    });
                    if (next == _ScanMode.barcode) {
                      _openBarcodeCameraWhenFree();
                    }
                  }
                },
              ),
            ),
            Expanded(flex: 5, child: _buildScannerArea()),
            Expanded(
              flex: 3,
              child: ReceiptPanel(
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
    if (!widget.isActive) return const ColoredBox(color: Colors.black);
    switch (_mode) {
      case _ScanMode.barcode:
        if (_waitingForCamera) {
          return const ColoredBox(
            color: Colors.black,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final scanWindow = Rect.fromCenter(
              center:
                  Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
              width: 250,
              height: 150,
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  // A retry creates a new controller; give it a fresh widget.
                  key: ObjectKey(scannerController),
                  controller: scannerController,
                  scanWindow: scanWindow,
                  onDetect: _onBarcodeDetected,
                  errorBuilder: (context, error) => _BarcodeCameraError(
                    onRetry: _retryBarcodeCamera,
                  ),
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
                  child: ViewfinderCorners(),
                ),
                // Torch toggle
                Positioned(
                  top: 12,
                  right: 12,
                  child: Material(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(24),
                    child: IconButton(
                      tooltip:
                          _torchOn ? 'Turn Off Flashlight' : 'Turn On Flashlight',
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

/// Shown when the barcode camera fails to start (for example, another app
/// is using it). Retry closes and reopens it.
class _BarcodeCameraError extends StatelessWidget {
  const _BarcodeCameraError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography, color: Colors.white70, size: 40),
              const SizedBox(height: 12),
              const Text(
                "The camera couldn't start.",
                style: TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
