import 'package:intl/intl.dart';

class AppFormatters {
  static final _rupiahFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final _dateTimeFormat = DateFormat('dd MMM yyyy, HH:mm', 'id_ID');
  static final _invoiceDateFormat = DateFormat('yyyyMMdd');

  /// Mengubah int 17500 -> "Rp 17.500"
  static String rupiah(int amount) => _rupiahFormat.format(amount);

  /// Mengubah DateTime -> "14 Des 2026, 14:30"
  static String dateTime(DateTime dt) => _dateTimeFormat.format(dt);

  /// Membuat nomor struk unik: INV-20261214-143025
  static String generateInvoiceNumber() {
    final now = DateTime.now();
    final datePart = _invoiceDateFormat.format(now);
    final timePart = DateFormat('HHmmss').format(now);
    return 'INV-$datePart-$timePart';
  }
}
