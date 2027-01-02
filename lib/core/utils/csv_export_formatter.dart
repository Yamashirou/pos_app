import 'package:intl/intl.dart';

import '../database/app_database.dart';

class CsvExportFormatter {
  static final _timestampFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

  static String escapeCell(String value) {
    final needsQuotes = value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String buildProductsCsv(List<Product> products) {
    final buffer = StringBuffer();
    buffer.writeln(
      'SKU,Nama Barang,Kategori,Harga Modal (Rp),Harga Jual (Rp),Stok,Batas Stok Tipis,Status Stok',
    );

    for (final p in products) {
      final status = p.stock == 0
          ? 'Habis'
          : (p.stock <= p.minStockAlert ? 'Menipis' : 'Aman');
      final row = [
        escapeCell(p.sku ?? '-'),
        escapeCell(p.name),
        escapeCell(p.category),
        p.buyPrice.toString(),
        p.sellPrice.toString(),
        p.stock.toString(),
        p.minStockAlert.toString(),
        escapeCell(status),
      ];
      buffer.writeln(row.join(','));
    }

    return buffer.toString();
  }

  static String buildTransactionsCsv(List<Transaction> transactions) {
    final buffer = StringBuffer();
    buffer.writeln(
      'No Nota,Tanggal,Metode Bayar,Status Bayar,Total Belanja (Rp),Laba Kotor (Rp),Dibayar (Rp),Kembalian (Rp)',
    );

    for (final t in transactions) {
      final row = [
        escapeCell(t.invoiceNumber),
        escapeCell(_timestampFormat.format(t.createdAt)),
        escapeCell(t.paymentMethod),
        escapeCell(t.paymentStatus),
        t.totalAmount.toString(),
        t.totalProfit.toString(),
        t.paymentAmount.toString(),
        t.changeAmount.toString(),
      ];
      buffer.writeln(row.join(','));
    }

    return buffer.toString();
  }
}
