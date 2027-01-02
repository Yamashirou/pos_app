import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/app_theme.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../inventory_providers.dart';
import '../../../pos/presentation/widgets/barcode_scanner_screen.dart';

/// Helper responsif: Layar penuh di HP (< 600px), Modal Dialog di Tablet (>= 600px)
Future<void> showProductForm(BuildContext context, {Product? product}) {
  final isTablet =
      MediaQuery.sizeOf(context).width >= AppTheme.tabletBreakpoint;

  if (isTablet) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 720),
          child: ProductFormContent(product: product, isDialog: true),
        ),
      ),
    );
  }

  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (context) =>
          ProductFormContent(product: product, isDialog: false),
    ),
  );
}

class ProductFormContent extends ConsumerStatefulWidget {
  final Product? product;
  final bool isDialog;

  const ProductFormContent({
    super.key,
    this.product,
    required this.isDialog,
  });

  @override
  ConsumerState<ProductFormContent> createState() => _ProductFormContentState();
}

class _ProductFormContentState extends ConsumerState<ProductFormContent> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _buyPriceController;
  late final TextEditingController _sellPriceController;
  late final TextEditingController _stockController;
  late final TextEditingController _minStockController;

  late String _selectedCategory;
  bool _isSaving = false;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameController = TextEditingController(text: p?.name ?? '');
    _skuController = TextEditingController(text: p?.sku ?? '');
    _buyPriceController =
        TextEditingController(text: p != null ? p.buyPrice.toString() : '');
    _sellPriceController =
        TextEditingController(text: p != null ? p.sellPrice.toString() : '');
    _stockController =
        TextEditingController(text: p != null ? p.stock.toString() : '0');
    _minStockController = TextEditingController(
        text: p != null ? p.minStockAlert.toString() : '5');

    final existingCategory = p?.category;
    _selectedCategory = (existingCategory != null &&
            defaultWarungCategories.contains(existingCategory))
        ? existingCategory
        : defaultWarungCategories.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _buyPriceController.dispose();
    _sellPriceController.dispose();
    _stockController.dispose();
    _minStockController.dispose();
    super.dispose();
  }

  /// Otomatis menumpuk 2 input menjadi 1 kolom saat layar sempit atau skala teks >= 1.3
  Widget _responsivePair(BuildContext context, Widget first, Widget second) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 380 || textScale >= 1.3) {
          return Column(
            children: [
              first,
              const SizedBox(height: 14),
              second,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      final db = ref.read(appDatabaseProvider);
      final id = widget.product?.id ?? const Uuid().v4();
      final skuText = _skuController.text.trim();

      final companion = ProductsCompanion.insert(
        id: id,
        name: _nameController.text.trim(),
        sku: drift.Value(skuText.isEmpty ? null : skuText),
        category: drift.Value(_selectedCategory),
        buyPrice: int.parse(_buyPriceController.text.trim()),
        sellPrice: int.parse(_sellPriceController.text.trim()),
        stock: drift.Value(int.parse(_stockController.text.trim())),
        minStockAlert: drift.Value(int.parse(_minStockController.text.trim())),
        isDeleted: const drift.Value(false),
        isSynced: const drift.Value(false),
        updatedAt: drift.Value(DateTime.now()),
      );

      await db.upsertProduct(companion);

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Perubahan barang disimpan.'
                  : 'Barang baru berhasil ditambahkan.',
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
    final buyPrice = int.tryParse(_buyPriceController.text.trim()) ?? 0;
    final sellPrice = int.tryParse(_sellPriceController.text.trim()) ?? 0;
    final profit = sellPrice - buyPrice;
    final hasPriceInputs = _buyPriceController.text.isNotEmpty &&
        _sellPriceController.text.isNotEmpty;
    final isLossWarning = hasPriceInputs && sellPrice < buyPrice;

    final formBody = Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        shrinkWrap: widget.isDialog,
        children: [
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nama Barang *',
              hintText: 'Contoh: Minyak Goreng 1 Liter',
              border: OutlineInputBorder(),
            ),
            validator: (val) => (val == null || val.trim().isEmpty)
                ? 'Nama barang wajib diisi'
                : null,
          ),
          const SizedBox(height: 14),
          _responsivePair(
            context,
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
              ),
              items: defaultWarungCategories
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(c, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedCategory = val);
              },
            ),
            TextFormField(
              controller: _skuController,
              decoration: InputDecoration(
                labelText: 'Kode / SKU (Opsional)',
                hintText: 'Contoh: SMB-005',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: 'Scan Barcode ke SKU',
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () async {
                    final code = await openBarcodeScanner(
                      context,
                      ref,
                      title: 'Scan Kode SKU Barang',
                    );
                    if (code != null && mounted) {
                      _skuController.text = code;
                    }
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _responsivePair(
            context,
            TextFormField(
              controller: _buyPriceController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              decoration: const InputDecoration(
                labelText: 'Harga Modal (Rp) *',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              validator: (val) {
                if (val == null || val.isEmpty) return 'Wajib diisi';
                if (int.tryParse(val) == null) return 'Harus angka';
                return null;
              },
            ),
            TextFormField(
              controller: _sellPriceController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              decoration: const InputDecoration(
                labelText: 'Harga Jual (Rp) *',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              validator: (val) {
                if (val == null || val.isEmpty) return 'Wajib diisi';
                if (int.tryParse(val) == null) return 'Harus angka';
                return null;
              },
            ),
          ),
          if (hasPriceInputs) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color:
                    isLossWarning ? Colors.amber.shade50 : Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isLossWarning
                      ? Colors.amber.shade400
                      : Colors.green.shade300,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isLossWarning
                        ? Icons.warning_amber_rounded
                        : Icons.trending_up,
                    color: isLossWarning
                        ? Colors.amber.shade900
                        : AppTheme.successColor,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isLossWarning
                          ? 'Perhatian: Harga jual lebih rendah dari modal (rugi ${AppFormatters.rupiah(profit.abs())}/unit). Tetap bisa disimpan jika sedang promo.'
                          : 'Estimasi laba kotor: ${AppFormatters.rupiah(profit)} / unit',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isLossWarning
                            ? Colors.amber.shade900
                            : Colors.green.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _responsivePair(
            context,
            TextFormField(
              controller: _stockController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Stok Saat Ini *',
                border: OutlineInputBorder(),
              ),
              validator: (val) => (val == null || int.tryParse(val) == null)
                  ? 'Isi angka stok'
                  : null,
            ),
            TextFormField(
              controller: _minStockController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Batas Stok Tipis *',
                helperText: 'Peringatan muncul <= angka ini',
                border: OutlineInputBorder(),
              ),
              validator: (val) => (val == null || int.tryParse(val) == null)
                  ? 'Isi angka batas'
                  : null,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveProduct,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save),
              label: Text(_isEditing ? 'Simpan Perubahan' : 'Tambah Barang'),
            ),
          ),
        ],
      ),
    );

    if (widget.isDialog) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text(_isEditing ? 'Edit Barang' : 'Tambah Barang Baru'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Flexible(child: formBody),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Barang' : 'Tambah Barang Baru'),
      ),
      body: formBody,
    );
  }
}
