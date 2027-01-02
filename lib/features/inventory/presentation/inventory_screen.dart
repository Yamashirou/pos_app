import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import 'inventory_providers.dart';
import 'widgets/product_form_dialog.dart';
import 'widgets/restock_dialog.dart';
import '../../sync/presentation/sync_status_button.dart';
import '../../../core/services/file_export_service.dart';
import '../../../core/services/stock_notification_service.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmSoftDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Barang?'),
        content: Text(
          'Barang "${product.name}" akan dihapus dari daftar stok & kasir.\n\n'
          'Riwayat transaksi lama yang memuat barang ini tetap aman dan tidak akan terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style:
                FilledButton.styleFrom(backgroundColor: AppTheme.dangerColor),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ya, Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(appDatabaseProvider).softDeleteProduct(product.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${product.name}" berhasil dihapus.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredProductsAsync = ref.watch(filteredInventoryProductsProvider);
    final lowStockAsync = ref.watch(lowStockProductsStreamProvider);
    final categories = ref.watch(inventoryCategoriesProvider);
    final selectedCategory = ref.watch(inventorySelectedCategoryProvider);
    final lowStockOnly = ref.watch(inventoryLowStockOnlyProvider);
    final searchQuery = ref.watch(inventorySearchQueryProvider);

    final lowStockCount = lowStockAsync.valueOrNull?.length ?? 0;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manajemen Stok'),
        actions: [
          IconButton(
            tooltip: 'Kirim Notifikasi Stok Menipis',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () async {
              final lowItems =
                  ref.read(lowStockProductsStreamProvider).valueOrNull ?? [];
              final sent = await ref
                  .read(stockNotificationServiceProvider)
                  .sendLowStockSummaryWithPrompt(context, lowItems);
              if (sent && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content:
                        Text('Notifikasi ringkasan stok dikirim ke perangkat.'),
                    backgroundColor: AppTheme.successColor,
                  ),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'Ekspor Stok ke CSV',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () async {
              final products =
                  ref.read(allProductsStreamProvider).valueOrNull ?? [];
              final service = ref.read(fileExportServiceProvider);
              final result = await service.exportProductsCsv(products);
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
          // Kolom Pencarian, Filter Stok Tipis & Kategori (aman di skala teks 150%)
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Cari nama barang atau kode SKU...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              ref
                                  .read(inventorySearchQueryProvider.notifier)
                                  .state = '';
                            },
                          )
                        : null,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onChanged: (value) {
                    ref.read(inventorySearchQueryProvider.notifier).state =
                        value;
                  },
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        selected: lowStockOnly,
                        showCheckmark: false,
                        avatar: Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: lowStockOnly
                              ? Colors.white
                              : AppTheme.dangerColor,
                        ),
                        label: Text(
                          'Stok Tipis ($lowStockCount)',
                          style: TextStyle(
                            color: lowStockOnly
                                ? Colors.white
                                : AppTheme.dangerColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: Colors.red.shade50,
                        selectedColor: AppTheme.dangerColor,
                        side: BorderSide(
                          color: lowStockOnly
                              ? AppTheme.dangerColor
                              : Colors.red.shade200,
                        ),
                        onSelected: (selected) {
                          ref
                              .read(inventoryLowStockOnlyProvider.notifier)
                              .state = selected;
                        },
                      ),
                      const SizedBox(width: 8),
                      for (int i = 0; i < categories.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(categories[i]),
                          selected: selectedCategory == categories[i],
                          onSelected: (_) {
                            ref
                                .read(
                                    inventorySelectedCategoryProvider.notifier)
                                .state = categories[i];
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Daftar Produk Responsif (ListView HP / Grid Tablet / maxWidth 1100px)
          Expanded(
            child: filteredProductsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Gagal memuat stok: $err')),
              data: (items) {
                if (items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
                              size: 56,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              lowStockOnly
                                  ? 'Semua stok barang masih aman!'
                                  : 'Barang tidak ditemukan.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              lowStockOnly
                                  ? 'Tidak ada barang yang berada di bawah batas minimum.'
                                  : 'Coba ubah kata kunci pencarian atau tambah barang baru.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide =
                        constraints.maxWidth >= AppTheme.tabletBreakpoint;

                    final content = isWide
                        ? GridView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount:
                                  constraints.maxWidth >= 1000 ? 3 : 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              mainAxisExtent: 192.0 * textScale,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, index) =>
                                _ProductInventoryCard(
                              product: items[index],
                              onRestock: () =>
                                  showRestockDialog(context, items[index]),
                              onEdit: () => showProductForm(
                                context,
                                product: items[index],
                              ),
                              onDelete: () => _confirmSoftDelete(items[index]),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) =>
                                _ProductInventoryCard(
                              product: items[index],
                              onRestock: () =>
                                  showRestockDialog(context, items[index]),
                              onEdit: () => showProductForm(
                                context,
                                product: items[index],
                              ),
                              onDelete: () => _confirmSoftDelete(items[index]),
                            ),
                          );

                    return Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child: content,
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showProductForm(context),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Barang'),
      ),
    );
  }
}

class _ProductInventoryCard extends StatelessWidget {
  final Product product;
  final VoidCallback onRestock;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProductInventoryCard({
    required this.product,
    required this.onRestock,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isOutOfStock = product.stock == 0;
    final isLowStock =
        product.stock > 0 && product.stock <= product.minStockAlert;
    final profit = product.sellPrice - product.buyPrice;

    final Color badgeBg;
    final Color badgeText;
    final String badgeLabel;

    if (isOutOfStock) {
      badgeBg = Colors.grey.shade200;
      badgeText = Colors.grey.shade800;
      badgeLabel = 'Habis (0)';
    } else if (isLowStock) {
      badgeBg = Colors.red.shade50;
      badgeText = AppTheme.dangerColor;
      badgeLabel = 'Tipis: ${product.stock}';
    } else {
      badgeBg = Colors.green.shade50;
      badgeText = AppTheme.successColor;
      badgeLabel = 'Stok: ${product.stock}';
    }

    return Card(
      color: Colors.white,
      elevation: 0.5,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isLowStock ? Colors.red.shade200 : Colors.grey.shade200,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${product.category}${product.sku != null ? ' • ${product.sku}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(
                      color: badgeText,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppFormatters.rupiah(product.sellPrice),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Modal ${AppFormatters.rupiah(product.buyPrice)} • Laba ${AppFormatters.rupiah(profit)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            Row(
              children: [
                Flexible(
                  child: OutlinedButton.icon(
                    onPressed: onRestock,
                    icon: const Icon(Icons.add_box_outlined, size: 16),
                    label: const Text(
                      'Restock',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Edit Barang',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Hapus Barang',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: AppTheme.dangerColor,
                  ),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
