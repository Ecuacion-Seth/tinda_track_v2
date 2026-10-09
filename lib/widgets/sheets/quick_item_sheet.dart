import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/validators.dart';

/// Modal bottom sheet for inputting an ad-hoc quick item not present in the catalog.
class QuickItemSheet extends StatefulWidget {
  final void Function({required String label, required double price}) onAdd;

  const QuickItemSheet({super.key, required this.onAdd});

  @override
  State<QuickItemSheet> createState() => _QuickItemSheetState();
}

class _QuickItemSheetState extends State<QuickItemSheet> {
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
        left: 20,
        right: 20,
        top: 24,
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
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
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
                  AppValidators.required(v, message: 'Enter a description'),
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
              validator: (v) =>
                  AppValidators.positiveNumber(v, message: 'Enter a valid price'),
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
