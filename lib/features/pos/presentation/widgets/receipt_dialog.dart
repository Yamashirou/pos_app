import 'package:flutter/material.dart';

import '../../../../core/constants/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../pos_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/file_export_service.dart';

Future<void> showReceiptDialog(BuildContext context, ReceiptSummary receipt) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => ReceiptDialog(receipt: receipt),
  );
}

class ReceiptDialog extends ConsumerWidget {
  final ReceiptSummary receipt;

  const ReceiptDialog({super.key, required this.receipt});

  String _buildPlainTextReceipt() {
    final buffer = StringBuffer();
    buffer.writeln('=== STRUK BELANJA ===');
    buffer.writeln('TOKO KELONTONG');
    buffer.writeln('No   : ${receipt.invoiceNumber}');
    buffer.writeln('Tgl  : ${AppFormatters.dateTime(receipt.createdAt)}');
    buffer.writeln('Bayar: ${receipt.paymentMethod}');
    buffer.writeln('-----------------------------');
    for (final item in receipt.items) {
      buffer.writeln(item.product.name);
      buffer.writeln(
        '  ${item.qty} x ${AppFormatters.rupiah(item.product.sellPrice)} = '
        '${AppFormatters.rupiah(item.subtotal)}',
      );
    }
    buffer.writeln('-----------------------------');
    buffer.writeln('TOTAL    : ${AppFormatters.rupiah(receipt.totalAmount)}');
    buffer.writeln('DIBAYAR  : ${AppFormatters.rupiah(receipt.paymentAmount)}');
    buffer.writeln('KEMBALI  : ${AppFormatters.rupiah(receipt.changeAmount)}');
    buffer.writeln('=============================');
    buffer.writeln('Terima kasih telah berbelanja!');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: Color(0xFFE6F4EA),
                child: Icon(
                  Icons.check_circle,
                  color: AppTheme.successColor,
                  size: 34,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Transaksi Berhasil!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                receipt.invoiceNumber,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5),
              ),
              Text(
                '${AppFormatters.dateTime(receipt.createdAt)} • ${receipt.paymentMethod}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const Divider(height: 24),

              // Rincian barang
              ...receipt.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        item.product.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          Text(
                            '${item.qty} x ${AppFormatters.rupiah(item.product.sellPrice)}',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            AppFormatters.rupiah(item.subtotal),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const Divider(height: 20),
              _ReceiptRow(
                label: 'Total Belanja',
                value: AppFormatters.rupiah(receipt.totalAmount),
                isBold: true,
              ),
              const SizedBox(height: 4),
              _ReceiptRow(
                label: 'Bayar (${receipt.paymentMethod})',
                value: AppFormatters.rupiah(receipt.paymentAmount),
              ),
              const SizedBox(height: 4),
              _ReceiptRow(
                label: 'Kembalian',
                value: AppFormatters.rupiah(receipt.changeAmount),
                isBold: true,
                valueColor: AppTheme.primaryColor,
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          icon: const Icon(Icons.save_alt, size: 18),
          label: const Text('Simpan .txt'),
          onPressed: () async {
            final service = ref.read(fileExportServiceProvider);
            final result = await service.exportReceiptText(
              invoiceNumber: receipt.invoiceNumber,
              receiptContent: _buildPlainTextReceipt(),
            );
            if (context.mounted) {
              await service.showExportFeedback(context, result);
            }
          },
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  const _ReceiptRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: isBold ? 14.5 : 13.5,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              fontSize: isBold ? 15 : 13.5,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
