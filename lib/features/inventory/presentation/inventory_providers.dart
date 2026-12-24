import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';

/// Daftar kategori baku toko kelontong
const List<String> defaultWarungCategories = [
  'Sembako',
  'Mie Instan',
  'Minuman',
  'Makanan Ringan',
  'Kebutuhan Rumah',
  'Lainnya',
];

final inventorySearchQueryProvider = StateProvider<String>((ref) => '');
final inventorySelectedCategoryProvider =
    StateProvider<String>((ref) => 'Semua');
final inventoryLowStockOnlyProvider = StateProvider<bool>((ref) => false);

/// Menggabungkan kategori baku + kategori lain yang mungkin ada di database
final inventoryCategoriesProvider = Provider<List<String>>((ref) {
  final productsAsync = ref.watch(allProductsStreamProvider);
  final categories = <String>{...defaultWarungCategories};

  productsAsync.whenData((items) {
    for (final item in items) {
      if (item.category.trim().isNotEmpty) {
        categories.add(item.category.trim());
      }
    }
  });

  return ['Semua', ...categories];
});

/// Daftar produk akhir setelah disaring pencarian, kategori, dan status stok tipis
final filteredInventoryProductsProvider =
    Provider<AsyncValue<List<Product>>>((ref) {
  final productsAsync = ref.watch(allProductsStreamProvider);
  final query = ref.watch(inventorySearchQueryProvider).trim().toLowerCase();
  final selectedCategory = ref.watch(inventorySelectedCategoryProvider);
  final lowStockOnly = ref.watch(inventoryLowStockOnlyProvider);

  return productsAsync.whenData((products) {
    return products.where((product) {
      final matchesQuery = query.isEmpty ||
          product.name.toLowerCase().contains(query) ||
          (product.sku?.toLowerCase().contains(query) ?? false);

      final matchesCategory =
          selectedCategory == 'Semua' || product.category == selectedCategory;

      final matchesLowStock =
          !lowStockOnly || product.stock <= product.minStockAlert;

      return matchesQuery && matchesCategory && matchesLowStock;
    }).toList();
  });
});
