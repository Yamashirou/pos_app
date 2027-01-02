import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/app_theme.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../pos_providers.dart';
import '../../../../core/services/stock_notification_service.dart';
import '../../domain/pos_validators.dart';

Future<ReceiptSummary?> showCheckoutDialog(BuildContext context) {
  return showDialog<ReceiptSummary>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const CheckoutDialog(),
  );
}

class CheckoutDialog extends ConsumerStatefulWidget {
  const CheckoutDialog({super.key});

  @override
  ConsumerState<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends ConsumerState<CheckoutDialog> {
  final _paymentController = TextEditingController();
  String _paymentMethod = 'Tunai';
  bool _isProcessing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final total = ref.read(cartTotalAmountProvider);
    _paymentController.text = total.toString();
  }

  @override
  void dispose() {
    _paymentController.dispose();
    super.dispose();
  }

  void _setCashNominal(int amount) {
    setState(() {
      _paymentController.text = amount.toString();
      _errorMessage = null;
    });
  }

  Future<void> _confirmCheckout() async {
    final items = List<CartItem>.from(ref.read(cartProvider));
    if (items.isEmpty) return;

    final totalAmount = ref.read(cartTotalAmountProvider);
    final totalProfit = ref.read(cartTotalProfitProvider);
    final paymentAmount = _paymentMethod == 'QRIS'
        ? totalAmount
        : (int.tryParse(_paymentController.text.trim()) ?? 0);

    final validation = PosValidators.validatePayment(
      totalAmount: totalAmount,
      paymentAmount: paymentAmount,
      paymentMethod: _paymentMethod,
    );
    if (!validation.isValid) {
      setState(() => _errorMessage = validation.errorMessage);
      return;
    }
    final changeAmount = validation.changeAmount;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final db = ref.read(appDatabaseProvider);
      const uuid = Uuid();
      final transactionId = uuid.v4();
      final invoiceNumber = AppFormatters.generateInvoiceNumber();
      final now = DateTime.now();

      final transactionData = TransactionsCompanion.insert(
        id: transactionId,
        invoiceNumber: invoiceNumber,
        totalAmount: totalAmount,
        totalProfit: totalProfit,
        paymentAmount: paymentAmount,
        changeAmount: changeAmount,
        paymentMethod: drift.Value(_paymentMethod),
        paymentStatus: const drift.Value('Lunas'),
        createdAt: drift.Value(now),
        isSynced: const drift.Value(false),
      );

      final itemsData = items.map((cartItem) {
        return TransactionItemsCompanion.insert(
          id: uuid.v4(),
          transactionId: transactionId,
          productId: cartItem.product.id,
          productNameSnapshot: cartItem.product.name,
          buyPriceSnapshot: cartItem.product.buyPrice,
          sellPriceSnapshot: cartItem.product.sellPrice,
          qty: cartItem.qty,
          subtotal: cartItem.subtotal,
        );
      }).toList();

      // Eksekusi transaksi ACID (simpan struk + simpan detail + potong stok serentak)
      await db.processCheckout(
        transactionData: transactionData,
        itemsData: itemsData,
      );

      // Kosongkan keranjang hanya jika database sukses menyimpan
      ref.read(cartProvider.notifier).clear();

      final newlyLowStock = items
          .where((item) =>
              (item.product.stock - item.qty) <= item.product.minStockAlert)
          .map((item) =>
              item.product.copyWith(stock: item.product.stock - item.qty))
          .toList();
      await ref
          .read(stockNotificationServiceProvider)
          .notifyLowStockAfterCheckoutSilently(newlyLowStock);

      final receipt = ReceiptSummary(
        invoiceNumber: invoiceNumber,
        createdAt: now,
        paymentMethod: _paymentMethod,
        totalAmount: totalAmount,
        paymentAmount: paymentAmount,
        changeAmount: changeAmount,
        items: items,
      );

      if (mounted) {
        Navigator.of(context).pop(receipt);
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalAmount = ref.watch(cartTotalAmountProvider);
    final totalItems = ref.watch(cartTotalItemsProvider);

    final paymentAmount = _paymentMethod == 'QRIS'
        ? totalAmount
        : (int.tryParse(_paymentController.text.trim()) ?? 0);
    final difference = paymentAmount - totalAmount;
    final isSufficient = paymentAmount >= totalAmount;

    return AlertDialog(
      title: const Text('Pembayaran'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Kartu Total Belanja
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text(
                      'Total Belanja ($totalItems item)',
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppFormatters.rupiah(totalAmount),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Pilih Metode Pembayaran
              const Text(
                'Metode Pembayaran',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'Tunai',
                    label: Text(
                      'Tunai',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: Icon(Icons.payments_outlined),
                  ),
                  ButtonSegment(
                    value: 'QRIS',
                    label: Text(
                      'QRIS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: Icon(Icons.qr_code_2),
                  ),
                ],
                selected: {_paymentMethod},
                onSelectionChanged: (selected) {
                  final method = selected.first;
                  setState(() {
                    _paymentMethod = method;
                    _errorMessage = null;
                    if (method == 'QRIS') {
                      _paymentController.text = totalAmount.toString();
                    }
                  });
                },
              ),
              const SizedBox(height: 16),

              // Input Nominal Uang (Khusus Tunai)
              if (_paymentMethod == 'Tunai') ...[
                TextField(
                  controller: _paymentController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Uang Diterima (Rp)',
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() => _errorMessage = null),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('Uang Pas'),
                      onPressed: () => _setCashNominal(totalAmount),
                    ),
                    for (final nominal in [10000, 20000, 50000, 100000])
                      ActionChip(
                        label: Text(AppFormatters.rupiah(nominal)),
                        onPressed: () => _setCashNominal(nominal),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isSufficient
                        ? Colors.green.shade50
                        : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isSufficient ? 'Uang Kembalian' : 'Uang Kurang',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: isSufficient
                                ? AppTheme.successColor
                                : AppTheme.dangerColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppFormatters.rupiah(difference.abs()),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isSufficient
                              ? AppTheme.successColor
                              : AppTheme.dangerColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Pastikan pembeli sudah menunjukkan bukti transfer QRIS berhasil sebelum menekan tombol konfirmasi.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppTheme.dangerColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isProcessing ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: (_isProcessing || !isSufficient) ? null : _confirmCheckout,
          icon: _isProcessing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_outline),
          label: const Text('Proses Bayar'),
        ),
      ],
    );
  }
}
