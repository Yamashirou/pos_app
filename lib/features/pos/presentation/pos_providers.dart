import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';

/// Item tunggal di dalam keranjang belanja kasir
class CartItem {
  final Product product;
  final int qty;

  const CartItem({
    required this.product,
    required this.qty,
  });

  int get subtotal => product.sellPrice * qty;
  int get profit => (product.sellPrice - product.buyPrice) * qty;

  CartItem copyWith({Product? product, int? qty}) {
    return CartItem(
      product: product ?? this.product,
      qty: qty ?? this.qty,
    );
  }
}

/// Ringkasan struk digital yang ditampilkan tepat setelah transaksi sukses
class ReceiptSummary {
  final String invoiceNumber;
  final DateTime createdAt;
  final String paymentMethod;
  final int totalAmount;
  final int paymentAmount;
  final int changeAmount;
  final List<CartItem> items;

  const ReceiptSummary({
    required this.invoiceNumber,
    required this.createdAt,
    required this.paymentMethod,
    required this.totalAmount,
    required this.paymentAmount,
    required this.changeAmount,
    required this.items,
  });
}

// --- FILTER KATALOG KASIR ---

final posSearchQueryProvider = StateProvider<String>((ref) => '');
final posSelectedCategoryProvider = StateProvider<String>((ref) => 'Semua');

final posCategoriesProvider = Provider<List<String>>((ref) {
  final productsAsync = ref.watch(allProductsStreamProvider);
  final categories = <String>{};

  productsAsync.whenData((items) {
    for (final item in items) {
      if (item.category.trim().isNotEmpty) {
        categories.add(item.category.trim());
      }
    }
  });

  final sorted = categories.toList()..sort();
  return ['Semua', ...sorted];
});

final filteredPosProductsProvider = Provider<AsyncValue<List<Product>>>((ref) {
  final productsAsync = ref.watch(allProductsStreamProvider);
  final query = ref.watch(posSearchQueryProvider).trim().toLowerCase();
  final selectedCategory = ref.watch(posSelectedCategoryProvider);

  return productsAsync.whenData((products) {
    return products.where((p) {
      final matchesQuery = query.isEmpty ||
          p.name.toLowerCase().contains(query) ||
          (p.sku?.toLowerCase().contains(query) ?? false);
      final matchesCategory =
          selectedCategory == 'Semua' || p.category == selectedCategory;
      return matchesQuery && matchesCategory;
    }).toList();
  });
});

// --- STATE MANAGEMENT KERANJANG BELANJA ---

class CartNotifier extends StateNotifier<List<CartItem>> {
  CartNotifier() : super(const []);

  /// Menambah 1 unit produk ke keranjang.
  /// Mengembalikan pesan error jika stok habis/tidak cukup, atau null jika berhasil.
  String? addProduct(Product product) {
    if (product.stock <= 0) {
      return 'Stok ${product.name} sedang habis.';
    }

    final existingIndex =
        state.indexWhere((item) => item.product.id == product.id);
    if (existingIndex == -1) {
      state = [...state, CartItem(product: product, qty: 1)];
      return null;
    }

    final currentItem = state[existingIndex];
    if (currentItem.qty >= product.stock) {
      return 'Jumlah beli sudah mencapai batas stok tersedia (${product.stock}).';
    }

    final updated = [...state];
    updated[existingIndex] = currentItem.copyWith(
      product: product,
      qty: currentItem.qty + 1,
    );
    state = updated;
    return null;
  }

  /// Menambah qty item yang sudah ada di keranjang
  String? incrementQty(String productId) {
    final index = state.indexWhere((item) => item.product.id == productId);
    if (index == -1) return null;

    final current = state[index];
    if (current.qty >= current.product.stock) {
      return 'Stok ${current.product.name} hanya tersisa ${current.product.stock}.';
    }

    final updated = [...state];
    updated[index] = current.copyWith(qty: current.qty + 1);
    state = updated;
    return null;
  }

  /// Mengurangi qty (hapus dari keranjang jika mencapai 0)
  void decrementQty(String productId) {
    final index = state.indexWhere((item) => item.product.id == productId);
    if (index == -1) return;

    final current = state[index];
    if (current.qty <= 1) {
      removeItem(productId);
      return;
    }

    final updated = [...state];
    updated[index] = current.copyWith(qty: current.qty - 1);
    state = updated;
  }

  void removeItem(String productId) {
    state = state.where((item) => item.product.id != productId).toList();
  }

  void clear() {
    state = const [];
  }

  /// Memperbarui data produk terbaru di keranjang (misal setelah edit harga/stok di tab Stok)
  void refreshProducts(List<Product> latestProducts) {
    if (state.isEmpty) return;
    final map = {for (final p in latestProducts) p.id: p};
    final refreshed = <CartItem>[];

    for (final item in state) {
      final latest = map[item.product.id];
      if (latest == null || latest.stock <= 0) continue;
      final clampedQty = item.qty > latest.stock ? latest.stock : item.qty;
      refreshed.add(CartItem(product: latest, qty: clampedQty));
    }
    state = refreshed;
  }
}

final cartProvider = StateNotifierProvider<CartNotifier, List<CartItem>>((ref) {
  return CartNotifier();
});

final cartTotalItemsProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider);
  return items.fold(0, (sum, item) => sum + item.qty);
});

final cartTotalAmountProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider);
  return items.fold(0, (sum, item) => sum + item.subtotal);
});

final cartTotalProfitProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider);
  return items.fold(0, (sum, item) => sum + item.profit);
});
