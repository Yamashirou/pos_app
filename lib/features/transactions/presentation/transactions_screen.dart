import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import '../../sync/presentation/sync_status_button.dart';
import '../../../core/services/file_export_service.dart';

enum TransactionFilter { semua, hariIni, tunai, qris }

final transactionFilterProvider =
    StateProvider<TransactionFilter>((ref) => TransactionFilter.semua);

final filteredTransactionsProvider =
    Provider<AsyncValue<List<Transaction>>>((ref) {
  final txAsync = ref.watch(allTransactionsStreamProvider);
  final filter = ref.watch(transactionFilterProvider);

  return txAsync.whenData((list) {
    final now = DateTime.now();
    return list.where((tx) {
      switch (filter) {
        case TransactionFilter.semua:
          return true;
        case TransactionFilter.hariIni:
          return tx.createdAt.year == now.year &&
              tx.createdAt.month == now.month &&
              tx.createdAt.day == now.day;
        case TransactionFilter.tunai:
          return tx.paymentMethod == 'Tunai';
        case TransactionFilter.qris:
          return tx.paymentMethod == 'QRIS';
      }
    }).toList();
  });
});

class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

  Future<void> _showTransactionDetail(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
  ) async {
    final items =
        await ref.read(appDatabaseProvider).getItemsByTransactionId(tx.id);
    if (!context.mounted) return;

    showDialog<void>(
      context: context,
      builder: (context) => _TransactionDetailDialog(tx: tx, items: items),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txAsync = ref.watch(filteredTransactionsProvider);
    final selectedFilter = ref.watch(transactionFilterProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Transaksi'),
        actions: [
          IconButton(
            tooltip: 'Ekspor Riwayat ke CSV',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () async {
              final transactions =
                  ref.read(filteredTransactionsProvider).valueOrNull ?? [];
              final service = ref.read(fileExportServiceProvider);
              final result = await service.exportTransactionsCsv(transactions);
              if (context.mounted) {
                await service.showExportFeedback(context, result);
              }
            },
          ),
          const SyncStatusButton(),
        ],
      ),
      body: Column(
        children: [
          // Filter bar tanpa tinggi statis -> aman di skala teks 150%
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip(
                      ref, selectedFilter, TransactionFilter.semua, 'Semua'),
                  const SizedBox(width: 8),
                  _buildFilterChip(ref, selectedFilter,
                      TransactionFilter.hariIni, 'Hari Ini'),
                  const SizedBox(width: 8),
                  _buildFilterChip(
                      ref, selectedFilter, TransactionFilter.tunai, 'Tunai'),
                  const SizedBox(width: 8),
                  _buildFilterChip(
                      ref, selectedFilter, TransactionFilter.qris, 'QRIS'),
                ],
              ),
            ),
          ),
          const Divider(height: 1),

          Expanded(
            child: txAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) =>
                  Center(child: Text('Gagal memuat riwayat: $err')),
              data: (transactions) {
                if (transactions.isEmpty) {
                  // Bisa digulir agar tidak overflow di HP landscape / teks besar
                  return LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: constraints.maxHeight),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.receipt_long_outlined,
                                    size: 56,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Belum ada riwayat transaksi.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Transaksi yang selesai di menu Kasir akan otomatis muncul di sini.',
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }

                // Batasi lebar maksimal 760px agar di tablet/jendela lebar tetap nyaman dibaca
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: transactions.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final tx = transactions[index];
                        return Card(
                          margin: EdgeInsets.zero,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () =>
                                _showTransactionDetail(context, ref, tx),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tx.invoiceNumber,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tx.paymentMethod == 'QRIS'
                                              ? Colors.blue.shade50
                                              : Colors.teal.shade50,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          tx.paymentMethod,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: tx.paymentMethod == 'QRIS'
                                                ? Colors.blue.shade800
                                                : AppTheme.primaryColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        AppFormatters.dateTime(tx.createdAt),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      Text(
                                        AppFormatters.rupiah(tx.totalAmount),
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.primaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
    WidgetRef ref,
    TransactionFilter selected,
    TransactionFilter value,
    String label,
  ) {
    return ChoiceChip(
      label: Text(label),
      selected: selected == value,
      onSelected: (_) =>
          ref.read(transactionFilterProvider.notifier).state = value,
    );
  }
}

class _TransactionDetailDialog extends StatelessWidget {
  final Transaction tx;
  final List<TransactionItem> items;

  const _TransactionDetailDialog({
    required this.tx,
    required this.items,
  });

  String _buildReceiptText() {
    final buffer = StringBuffer();
    buffer.writeln('=== STRUK BELANJA ===');
    buffer.writeln('No   : ${tx.invoiceNumber}');
    buffer.writeln('Tgl  : ${AppFormatters.dateTime(tx.createdAt)}');
    buffer.writeln('Bayar: ${tx.paymentMethod}');
    buffer.writeln('-----------------------------');
    for (final item in items) {
      buffer.writeln(item.productNameSnapshot);
      buffer.writeln(
        '  ${item.qty} x ${AppFormatters.rupiah(item.sellPriceSnapshot)} = '
        '${AppFormatters.rupiah(item.subtotal)}',
      );
    }
    buffer.writeln('-----------------------------');
    buffer.writeln('TOTAL   : ${AppFormatters.rupiah(tx.totalAmount)}');
    buffer.writeln('DIBAYAR : ${AppFormatters.rupiah(tx.paymentAmount)}');
    buffer.writeln('KEMBALI : ${AppFormatters.rupiah(tx.changeAmount)}');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tx.invoiceNumber, style: const TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${AppFormatters.dateTime(tx.createdAt)} • ${tx.paymentMethod}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
              ),
              const Divider(height: 20),
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.productNameSnapshot,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '${item.qty} x ${AppFormatters.rupiah(item.sellPriceSnapshot)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppFormatters.rupiah(item.subtotal),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 20),
              _detailRow('Total Belanja', AppFormatters.rupiah(tx.totalAmount),
                  bold: true),
              const SizedBox(height: 4),
              _detailRow('Dibayar', AppFormatters.rupiah(tx.paymentAmount)),
              const SizedBox(height: 4),
              _detailRow('Kembalian', AppFormatters.rupiah(tx.changeAmount),
                  bold: true),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Salin'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: _buildReceiptText()));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Teks struk disalin.')),
              );
            }
          },
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tutup'),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value, {bool bold = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style:
              TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600),
        ),
      ],
    );
  }
}
