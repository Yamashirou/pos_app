import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import 'pos_providers.dart';
import 'widgets/cart_panel.dart';
import '../../sync/presentation/sync_status_button.dart';
import '../domain/pos_validators.dart';
import 'widgets/barcode_scanner_screen.dart';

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

  Future<void> _scanBarcodeToCart() async {
    final code = await openBarcodeScanner(
      context,
      ref,
      title: 'Scan Barcode Barang',
    );
    if (code == null || !mounted) return;

    final products = ref.read(allProductsStreamProvider).valueOrNull ?? [];
    final matched = PosValidators.findProductBySku(products, code);

    if (matched == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Kode "$code" belum terdaftar di katalog stok.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      return;
    }

    _handleProductTap(matched);
  }

  @override
  Widget build(BuildContext context) {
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

    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(14) / 14;
    // Tinggi kartu dihitung dari ukuran teks nyata (bukan angka statis),
    // sehingga tetap muat saat skala teks sistem 150% - 200%.
    final cardExtent = _PosProductCard.estimateHeight(textScaler);

    final qtyByProductId = {
      for (final item in cartItems) item.product.id: item.qty,
    };

    Widget buildCatalogSection({required bool hasFloatingBar}) {
      final header = Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                          ref.read(posSearchQueryProvider.notifier).state = '';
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
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int i = 0; i < categories.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(categories[i]),
                      selected: selectedCategory == categories[i],
                      onSelected: (_) {
                        ref.read(posSelectedCategoryProvider.notifier).state =
                            categories[i];
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );

      Widget messageSliver(Widget child) => SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(padding: const EdgeInsets.all(24), child: child),
            ),
          );

      final catalogSliver = productsAsync.when(
        loading: () => messageSliver(const CircularProgressIndicator()),
        error: (err, _) => messageSliver(Text('Gagal memuat katalog: $err')),
        data: (products) {
          if (products.isEmpty) {
            return messageSliver(
              Text(
                'Barang tidak ditemukan.\nCek kata kunci atau tambah barang di menu Stok.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
            );
          }

          return SliverPadding(
            padding: EdgeInsets.fromLTRB(
              12,
              12,
              12,
              hasFloatingBar ? (92 * textScale) : 16,
            ),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: cardExtent,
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
            ),
          );
        },
      );

      return LayoutBuilder(
        builder: (context, constraints) {
          // Layar pendek (HP landscape / skala teks besar / keyboard terbuka):
          // kolom pencarian ikut digulir bersama katalog agar tidak overflow.
          final isShort = constraints.maxHeight < 220 + 140 * textScale;
          if (isShort) {
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: header),
                const SliverToBoxAdapter(child: Divider(height: 1)),
                catalogSliver,
              ],
            );
          }
          return Column(
            children: [
              header,
              const Divider(height: 1),
              Expanded(child: CustomScrollView(slivers: [catalogSliver])),
            ],
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasir (POS)'),
        actions: [
          IconButton(
            tooltip: 'Scan Barcode Barang',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanBarcodeToCart,
          ),
          const SyncStatusButton(),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final useSplitView = constraints.maxWidth >= 680;

          if (useSplitView) {
            final cartWidth = constraints.maxWidth >= 900 ? 360.0 : 310.0;
            return Row(
              children: [
                Expanded(child: buildCatalogSection(hasFloatingBar: false)),
                const VerticalDivider(width: 1),
                SizedBox(
                  width: cartWidth,
                  child: const CartPanel(isBottomSheet: false),
                ),
              ],
            );
          }

          return Stack(
            children: [
              buildCatalogSection(hasFloatingBar: totalItems > 0),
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
                          horizontal: 16,
                          vertical: 12,
                        ),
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
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    AppFormatters.rupiah(totalAmount),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Bayar',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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

  /// Perkiraan tinggi kartu berdasarkan skala teks pengguna.
  static double estimateHeight(TextScaler scaler) {
    const lineHeight = 1.5;
    final textHeight = (scaler.scale(11) + 4) * lineHeight + // kategori/badge
        scaler.scale(13.5) * lineHeight * 2 + // nama (maks 2 baris)
        scaler.scale(14.5) * lineHeight + // harga
        scaler.scale(11.5) * lineHeight; // stok
    return textHeight + 20 /* padding */ + 4 /* border */ + 12 /* jarak */;
  }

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
              Flexible(
                child: Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isOutOfStock ? Colors.grey.shade500 : Colors.black87,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Harga tidak boleh terpotong: dikecilkan otomatis bila sempit
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      AppFormatters.rupiah(product.sellPrice),
                      maxLines: 1,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color:
                            isOutOfStock ? Colors.grey : AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
