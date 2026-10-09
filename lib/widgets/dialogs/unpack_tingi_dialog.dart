import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/item.dart';

/// Dialog to break down parent wholesale boxes into retail tingi units.
class UnpackTingiDialog extends StatefulWidget {
  final Item childItem;
  final Item parentItem;

  const UnpackTingiDialog({
    super.key,
    required this.childItem,
    required this.parentItem,
  });

  @override
  State<UnpackTingiDialog> createState() => _UnpackTingiDialogState();
}

class _UnpackTingiDialogState extends State<UnpackTingiDialog> {
  final _controller = TextEditingController(text: '1');
  final _formKey = GlobalKey<FormState>();
  int _boxes = 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_boxes);
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final piecesProduced = _boxes * widget.childItem.piecesPerUnit;

    return AlertDialog(
      title: Text('Unpack for Tingi: ${widget.childItem.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Parent item: ${widget.parentItem.name}\nAvailable boxes: ${widget.parentItem.quantity}',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            Text(
              'Conversion rate: 1 box = ${widget.childItem.piecesPerUnit} pieces',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            TextFormField(
              autofocus: true,
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (val) {
                setState(() {
                  _boxes = int.tryParse(val) ?? 0;
                });
              },
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Number of boxes to unpack',
                border: const OutlineInputBorder(),
                helperText:
                    'Yields +$piecesProduced pcs to ${widget.childItem.name}',
              ),
              validator: (value) {
                final qty = int.tryParse(value ?? '');
                if (qty == null || qty <= 0) {
                  return 'Enter at least 1 box';
                }
                if (qty > widget.parentItem.quantity) {
                  return 'Only ${widget.parentItem.quantity} boxes available';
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
        FilledButton.icon(
          icon: const Icon(Icons.unarchive_outlined),
          onPressed: widget.parentItem.quantity > 0 ? _submit : null,
          label: const Text('Unpack Box'),
        ),
      ],
    );
  }
}
