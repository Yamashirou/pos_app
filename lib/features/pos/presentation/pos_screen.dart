import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import 'pos_providers.dart';
import 'widgets/cart_panel.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _handleProductTap(Product product) {
    final err = ref.read(cartProvider.notifier).addProduct(product);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(err),
            backgroundColor: AppTheme.warningColor,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  void _openMobileCartSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: const ClipRRect(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          child: CartPanel(isBottomSheet: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sinkronkan stok/harga keranjang jika ada perubahan dari tab Manajemen Stok
    ref.listen<AsyncValue<List<Product>>>(allProductsStreamProvider, (_, next) {
      next.whenData((latestProducts) {
        ref.read(cartProvider.notifier).refreshProducts(latestProducts);
      });
    });

    final productsAsync = ref.watch(filteredPosProductsProvider);
    final categories = ref.watch(posCategoriesProvider);
    final selectedCategory = ref.watch(posSelectedCategoryProvider);
    final searchQuery = ref.watch(posSearchQueryProvider);
    final cartItems = ref.watch(cartProvider);
    final totalItems = ref.watch(cartTotalItemsProvider);
    final totalAmount = ref.watch(cartTotalAmountProvider);

    final qtyByProductId = {
      for (final item in cartItems) item.product.id: item.qty,
    };

    Widget buildCatalogSection(
        {required int crossAxisCount, required bool hasFloatingBar}) {
      return Column(
        children: [
          // Bar Pencarian & Filter Kategori
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Cari barang atau kode SKU...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              ref.read(posSearchQueryProvider.notifier).state =
                                  '';
                            },
                          )
                        : null,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onChanged: (value) {
                    ref.read(posSearchQueryProvider.notifier).state = value;
                  },
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = categories[index];
                      return ChoiceChip(
                        label: Text(cat),
                        selected: selectedCategory == cat,
                        onSelected: (_) {
                          ref.read(posSelectedCategoryProvider.notifier).state =
                              cat;
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Grid Produk
          Expanded(
            child: productsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) =>
                  Center(child: Text('Gagal memuat katalog: $err')),
              data: (products) {
                if (products.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Barang tidak ditemukan.\nCek kata kunci atau tambah barang di menu Stok.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ),
                  );
                }

                return GridView.builder(
                  padding:
                      EdgeInsets.fromLTRB(12, 12, 12, hasFloatingBar ? 88 : 16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    mainAxisExtent: 138,
                  ),
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    final inCartQty = qtyByProductId[product.id] ?? 0;
                    return _PosProductCard(
                      product: product,
                      inCartQty: inCartQty,
                      onTap: () => _handleProductTap(product),
                    );
                  },
                );
              },
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasir (POS)'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isTablet = constraints.maxWidth >= AppTheme.tabletBreakpoint;

          if (isTablet) {
            final gridColumns = constraints.maxWidth >= 980 ? 4 : 3;
            return Row(
              children: [
                Expanded(
                  flex: 65,
                  child: buildCatalogSection(
                    crossAxisCount: gridColumns,
                    hasFloatingBar: false,
                  ),
                ),
                const VerticalDivider(width: 1),
                const SizedBox(
                  width: 360,
                  child: CartPanel(isBottomSheet: false),
                ),
              ],
            );
          }

          // Mode HP (< 600px): Katalog + Floating Cart Bar di bawah
          return Stack(
            children: [
              buildCatalogSection(
                crossAxisCount: 2,
                hasFloatingBar: totalItems > 0,
              ),
              if (totalItems > 0)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(14),
                    color: AppTheme.primaryColor,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _openMobileCartSheet,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            const Icon(Icons.shopping_cart,
                                color: Colors.white),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$totalItems item di keranjang',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    AppFormatters.rupiah(totalAmount),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Text(
                              'Bayar',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right,
                                color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PosProductCard extends StatelessWidget {
  final Product product;
  final int inCartQty;
  final VoidCallback onTap;

  const _PosProductCard({
    required this.product,
    required this.inCartQty,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isOutOfStock = product.stock <= 0;
    final isLowStock = !isOutOfStock && product.stock <= product.minStockAlert;

    return Card(
      margin: EdgeInsets.zero,
      elevation: inCartQty > 0 ? 1.5 : 0.5,
      color: isOutOfStock ? Colors.grey.shade100 : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: inCartQty > 0 ? AppTheme.primaryColor : Colors.grey.shade200,
          width: inCartQty > 0 ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      product.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                  ),
                  if (inCartQty > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${inCartQty}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: isOutOfStock ? Colors.grey.shade500 : Colors.black87,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppFormatters.rupiah(product.sellPrice),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                      color: isOutOfStock ? Colors.grey : AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isOutOfStock
                        ? 'Stok Habis'
                        : (isLowStock
                            ? 'Sisa ${product.stock} (Tipis)'
                            : 'Stok: ${product.stock}'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isLowStock || isOutOfStock
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isOutOfStock
                          ? Colors.grey.shade600
                          : (isLowStock
                              ? AppTheme.dangerColor
                              : Colors.grey.shade700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
