import '../../../core/database/app_database.dart';

class PaymentValidationResult {
  final bool isValid;
  final int changeAmount;
  final int shortageAmount;
  final String? errorMessage;

  const PaymentValidationResult({
    required this.isValid,
    required this.changeAmount,
    required this.shortageAmount,
    this.errorMessage,
  });
}

class PosValidators {
  static Product? findProductBySku(List<Product> products, String rawCode) {
    final normalized = rawCode.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    for (final product in products) {
      final sku = product.sku?.trim().toLowerCase();
      if (sku != null && sku == normalized) {
        return product;
      }
    }
    return null;
  }

  static PaymentValidationResult validatePayment({
    required int totalAmount,
    required int paymentAmount,
    required String paymentMethod,
  }) {
    if (totalAmount <= 0) {
      return const PaymentValidationResult(
        isValid: false,
        changeAmount: 0,
        shortageAmount: 0,
        errorMessage: 'Total belanja harus lebih dari Rp 0.',
      );
    }

    if (paymentMethod == 'QRIS') {
      return const PaymentValidationResult(
        isValid: true,
        changeAmount: 0,
        shortageAmount: 0,
      );
    }

    if (paymentAmount < totalAmount) {
      return PaymentValidationResult(
        isValid: false,
        changeAmount: 0,
        shortageAmount: totalAmount - paymentAmount,
        errorMessage: 'Nominal uang diterima kurang dari total belanja.',
      );
    }

    return PaymentValidationResult(
      isValid: true,
      changeAmount: paymentAmount - totalAmount,
      shortageAmount: 0,
    );
  }
}
