import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../models/item.dart';
import '../providers/inventory_provider.dart';
import '../repositories/item_repository.dart';
import '../utils/camera_handoff.dart';
import 'restock_scan_screen.dart';

class EditItemScreen extends StatefulWidget {
  final Item item;

  const EditItemScreen({super.key, required this.item});

  @override
  State<EditItemScreen> createState() => _EditItemScreenState();
}

class _EditItemScreenState extends State<EditItemScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  late final TextEditingController _quantityController;
  late final TextEditingController _barcodeController;
  late String? _selectedCategoryId;
  DateTime? _expirationDate;
  String? _parentItemId;
  late final TextEditingController _piecesPerUnitController;
  bool _isSaving = false;

  InventoryProvider get inventory => context.read<InventoryProvider>();

  /// Parent (wholesale) candidates come from the whole catalog, not the
  /// inventory screen's first page, so any box can be linked.
  List<Item> _parentCandidates = const [];
  bool _parentsLoaded = false;

  Future<void> _loadParentCandidates() async {
    final all = await context.read<ItemRepository>().getAllItems();
    if (!mounted) return;
    setState(() {
      _parentCandidates = all
          .where((i) => i.parentItemId == null || i.parentItemId!.isEmpty)
          .toList();
      _parentsLoaded = true;
    });
  }

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nameController = TextEditingController(text: item.name);
    _priceController = TextEditingController(text: item.price.toStringAsFixed(2));
    _costController = TextEditingController(
      text: item.costPrice > 0 ? item.costPrice.toStringAsFixed(2) : '',
    );
    _quantityController = TextEditingController(text: '${item.quantity}');
    _barcodeController = TextEditingController(text: item.barcode ?? '');
    _piecesPerUnitController = TextEditingController(
      text: '${item.piecesPerUnit > 0 ? item.piecesPerUnit : 1}',
    );
    _selectedCategoryId = item.categoryId;
    _parentItemId = item.parentItemId;
    if (item.expirationDate != null) {
      _expirationDate = DateTime.tryParse(item.expirationDate!);
    }
    _loadParentCandidates();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _costController.dispose();
    _quantityController.dispose();
    _barcodeController.dispose();
    _piecesPerUnitController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expirationDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      helpText: 'Select Expiration Date',
    );
    if (picked != null) setState(() => _expirationDate = picked);
  }

  Future<void> _scanBarcode() async {
    HapticFeedback.selectionClick();
    final barcode = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => const _BarcodeSheet(),
    );
    if (barcode != null && barcode.isNotEmpty && mounted) {
      setState(() => _barcodeController.text = barcode);
    }
  }

  Future<void> _countWithCamera() async {
    HapticFeedback.selectionClick();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RestockScanScreen(
          targetItem: widget.item,
          onRestock: (item, quantity) {
            final currentQty = int.tryParse(_quantityController.text) ?? widget.item.quantity;
            setState(() {
              _quantityController.text = '${currentQty + quantity}';
            });
            Navigator.of(context).pop();
          },
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final pieces = int.tryParse(_piecesPerUnitController.text.trim()) ?? 1;
    final updated = widget.item.copyWith(
      name: _nameController.text.trim(),
      categoryId: _selectedCategoryId,
      price: double.parse(_priceController.text.trim()),
      costPrice: double.tryParse(_costController.text.trim()) ?? 0.0,
      quantity: int.parse(_quantityController.text.trim()),
      barcode: _barcodeController.text.trim(),
      updatedAt: DateTime.now().toIso8601String(),
      expirationDate: _expirationDate?.toIso8601String().substring(0, 10),
      parentItemId: _parentItemId,
      piecesPerUnit: _parentItemId != null ? (pieces > 0 ? pieces : 1) : 1,
    );

    final success = await inventory.updateItem(updated);
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${updated.name} updated'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } else {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not update item. Try again.'),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<InventoryProvider>().categories;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Item')),
      body: categories.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(fontSize: 18),
                    decoration: const InputDecoration(
                      labelText: 'Item Name',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                            ? 'Item name is required'
                            : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCategoryId,
                    items: categories
                        .map(
                          (cat) => DropdownMenuItem(
                            value: cat.id,
                            child: Text(cat.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _selectedCategoryId = value),
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Selling price + Cost price side by side
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                          ],
                          style: const TextStyle(fontSize: 18),
                          decoration: const InputDecoration(
                            labelText: 'Selling Price (₱)',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final price = double.tryParse(value ?? '');
                            if (price == null || price <= 0) return 'Enter a valid price';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _costController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                          ],
                          style: const TextStyle(fontSize: 18),
                          decoration: const InputDecoration(
                            labelText: 'Cost Price (₱)',
                            helperText: 'Wholesale / purchase cost',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _quantityController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(fontSize: 18),
                    decoration: InputDecoration(
                      labelText: 'Quantity',
                      helperText: 'Tap camera to count or restock with photo',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Count items with camera',
                        icon: Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.amber.shade800,
                        ),
                        onPressed: _countWithCamera,
                      ),
                    ),
                    validator: (value) {
                      final qty = int.tryParse(value ?? '');
                      if (qty == null || qty < 0) return 'Enter a valid quantity';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _barcodeController,
                    keyboardType: TextInputType.number,
                    maxLength: 13,
                    style: const TextStyle(fontSize: 18),
                    decoration: InputDecoration(
                      labelText: 'Barcode (optional)',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Scan barcode',
                        icon: Icon(
                          Icons.qr_code_scanner,
                          color: Colors.amber.shade800,
                        ),
                        onPressed: _scanBarcode,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Expiration Date picker
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.event,
                      color: _expirationDate != null
                          ? Colors.amber.shade800
                          : Colors.grey,
                    ),
                    title: Text(
                      _expirationDate != null
                          ? 'Expires: ${DateFormat('MMM d, yyyy').format(_expirationDate!)}'
                          : 'Expiration Date (optional)',
                      style: TextStyle(
                        color: _expirationDate != null ? null : Colors.grey.shade600,
                      ),
                    ),
                    trailing: _expirationDate != null
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() => _expirationDate = null),
                          )
                        : null,
                    onTap: _pickExpiryDate,
                  ),
                  const Divider(height: 32),
                  Text(
                    'Tingi / Packaging Breakdown',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  // Built only once the catalog is loaded: a value missing from
                  // `items` would trip DropdownButtonFormField's assertion.
                  if (_parentsLoaded) DropdownButtonFormField<String?>(
                    initialValue: _parentCandidates.any((p) => p.id == _parentItemId)
                        ? _parentItemId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Parent Wholesale Pack/Box (Optional)',
                      helperText: 'Link to a parent box if this item is sold per piece (tingi)',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None (Independent Item)'),
                      ),
                      ..._parentCandidates
                          .where((i) => i.id != widget.item.id)
                          .map(
                            (parent) => DropdownMenuItem<String?>(
                              value: parent.id,
                              child: Text('${parent.name} (Stock: ${parent.quantity})'),
                            ),
                          ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _parentItemId = val;
                      });
                    },
                  ),
                  if (_parentItemId != null) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _piecesPerUnitController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Pieces per Wholesale Box/Pack',
                        helperText: 'Number of retail pieces unpacked from 1 parent box',
                        border: OutlineInputBorder(),
                      ),
                      validator: (val) {
                        if (_parentItemId == null) return null;
                        final p = int.tryParse(val ?? '');
                        if (p == null || p <= 0) return 'Enter a valid count (>0)';
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 56,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.amber.shade700,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: _isSaving ? null : _save,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            )
                          : const Icon(Icons.update),
                      label: Text(_isSaving ? 'Saving...' : 'UPDATE ITEM'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Bottom sheet with an embedded live barcode scanner.
class _BarcodeSheet extends StatefulWidget {
  const _BarcodeSheet();

  @override
  State<_BarcodeSheet> createState() => _BarcodeSheetState();
}

class _BarcodeSheetState extends State<_BarcodeSheet> {
  MobileScannerController? _controller;

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) CameraHandoff.registerRelease(controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _controller ??= MobileScannerController(
      formats: const [
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
      ],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Stack(
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: (capture) {
                for (final barcode in capture.barcodes) {
                  final value = barcode.rawValue;
                  if (value != null && value.isNotEmpty) {
                    Navigator.of(context).pop(value);
                    return;
                  }
                }
              },
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: IconButton.filledTonal(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: double.infinity,
                color: Colors.black54,
                padding: const EdgeInsets.all(14),
                child: const Text(
                  'Point the camera at a product barcode',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
