import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/item.dart';
import '../providers/inventory_provider.dart';
import '../repositories/item_repository.dart';

class AddItemScreen extends StatefulWidget {
  final String? initialBarcode;

  const AddItemScreen({super.key, this.initialBarcode});

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  late final TextEditingController _quantityController;
  late final TextEditingController _barcodeController;
  String? _selectedCategoryId;
  DateTime? _expirationDate;
  String? _parentItemId;
  late final TextEditingController _piecesPerUnitController;
  bool _isSaving = false;

  InventoryProvider get inventory => context.read<InventoryProvider>();

  /// Parent (wholesale) candidates come from the whole catalog, not the
  /// inventory screen's first page, so any box can be linked.
  List<Item> _parentCandidates = const [];

  Future<void> _loadParentCandidates() async {
    final all = await context.read<ItemRepository>().getAllItems();
    if (!mounted) return;
    setState(() {
      _parentCandidates = all
          .where((i) => i.parentItemId == null || i.parentItemId!.isEmpty)
          .toList();
    });
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _priceController = TextEditingController();
    _costController = TextEditingController();
    _quantityController = TextEditingController(text: '0');
    _barcodeController = TextEditingController(
      text: widget.initialBarcode ?? '',
    );
    _piecesPerUnitController = TextEditingController(text: '1');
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final categoryId =
        _selectedCategoryId ??
        (inventory.categories.isNotEmpty ? inventory.categories.first.id : null);
    if (categoryId == null) return;

    setState(() => _isSaving = true);

    final pieces = int.tryParse(_piecesPerUnitController.text.trim()) ?? 1;
    final item = Item(
      id: const Uuid().v4(),
      name: _nameController.text.trim(),
      categoryId: categoryId,
      price: double.parse(_priceController.text.trim()),
      costPrice: double.tryParse(_costController.text.trim()) ?? 0.0,
      quantity: int.parse(_quantityController.text.trim()),
      barcode: _barcodeController.text.trim(),
      updatedAt: DateTime.now().toIso8601String(),
      expirationDate: _expirationDate?.toIso8601String().substring(0, 10),
      parentItemId: _parentItemId,
      piecesPerUnit: _parentItemId != null ? (pieces > 0 ? pieces : 1) : 1,
    );

    // Duplicate barcode guard.
    final barcode = item.barcode;
    if (barcode != null && barcode.isNotEmpty) {
      // Checked against the database, not just the loaded page.
      final existing =
          await context.read<ItemRepository>().getItemByBarcode(barcode);
      if (existing != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Barcode already used by "${existing.name}"'),
            backgroundColor: Colors.red.shade400,
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (mounted) setState(() => _isSaving = false);
        return;
      }
    }

    final success = await inventory.addItem(item);
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${item.name} saved'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } else {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not save item. Try again.'),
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
      appBar: AppBar(title: const Text('New Item')),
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
                    initialValue: _selectedCategoryId ?? categories.first.id,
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
                  // Price & Cost side by side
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
                    decoration: const InputDecoration(
                      labelText: 'Initial Quantity',
                      border: OutlineInputBorder(),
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
                      helperText: 'Scan-ready numeric code, up to 13 digits',
                      suffixIcon: widget.initialBarcode == null
                          ? const Icon(Icons.qr_code)
                          : const Icon(Icons.check_circle, color: Colors.green),
                      border: const OutlineInputBorder(),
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
                  DropdownButtonFormField<String?>(
                    initialValue: _parentItemId,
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
                      ..._parentCandidates.map(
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
                      onPressed: _isSaving ? null : _save,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            )
                          : const Icon(Icons.save),
                      label: Text(_isSaving ? 'Saving...' : 'SAVE ITEM'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
