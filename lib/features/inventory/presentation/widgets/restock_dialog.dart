import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_theme.dart';
import '../../../../core/database/app_database.dart';

Future<void> showRestockDialog(BuildContext context, Product product) {
  return showDialog<void>(
    context: context,
    builder: (context) => RestockDialog(product: product),
  );
}

class RestockDialog extends ConsumerStatefulWidget {
  final Product product;

  const RestockDialog({super.key, required this.product});

  @override
  ConsumerState<RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends ConsumerState<RestockDialog> {
  final _qtyController = TextEditingController(text: '10');
  bool _isSaving = false;

  int get _addedQty => int.tryParse(_qtyController.text) ?? 0;

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  void _setQuickQty(int qty) {
    setState(() {
      _qtyController.text = qty.toString();
    });
  }

  Future<void> _submit() async {
    if (_addedQty <= 0) return;
    setState(() => _isSaving = true);

    try {
      await ref
          .read(appDatabaseProvider)
          .adjustStock(widget.product.id, _addedQty);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Stok ${widget.product.name} bertambah +$_addedQty '
              '(menjadi ${widget.product.stock + _addedQty})',
            ),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectedStock = widget.product.stock + _addedQty;

    return AlertDialog(
      title: const Text('Tambah Stok Masuk (Restock)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.product.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'Stok saat ini: ${widget.product.stock}  →  Setelah restock: $projectedStock',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _qtyController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Jumlah barang masuk',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.add_box_outlined),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final quick in [5, 10, 20, 40])
                  ActionChip(
                    label: Text('+$quick'),
                    onPressed: () => _setQuickQty(quick),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: (_isSaving || _addedQty <= 0) ? null : _submit,
          icon: const Icon(Icons.check),
          label: const Text('Simpan Stok'),
        ),
      ],
    );
  }
}
