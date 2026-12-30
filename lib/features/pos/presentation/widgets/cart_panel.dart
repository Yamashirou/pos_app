import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../pos_providers.dart';
import 'checkout_dialog.dart';
import 'receipt_dialog.dart';

class CartPanel extends ConsumerWidget {
  final bool isBottomSheet;

  const CartPanel({
    super.key,
    this.isBottomSheet = false,
  });

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppTheme.warningColor,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _handleCheckout(BuildContext context) async {
    final navigator = Navigator.of(context);
    final receipt = await showCheckoutDialog(context);
    if (receipt == null) return;

    // Jika sedang terbuka di BottomSheet (Mode HP), tutup BottomSheet terlebih dahulu
    if (isBottomSheet && navigator.canPop()) {
      navigator.pop();
    }

    if (context.mounted) {
      await showReceiptDialog(context, receipt);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(cartProvider);
    final totalItems = ref.watch(cartTotalItemsProvider);
    final totalAmount = ref.watch(cartTotalAmountProvider);
    final cartNotifier = ref.read(cartProvider.notifier);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Row(
        children: [
          const Icon(Icons.shopping_cart_outlined,
              color: AppTheme.primaryColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Keranjang ($totalItems)',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (items.isNotEmpty)
            // Di skala teks besar cukup tampilkan ikon agar judul tidak terhimpit
            textScale > 1.3
                ? IconButton(
                    tooltip: 'Kosongkan keranjang',
                    onPressed: cartNotifier.clear,
                    color: AppTheme.dangerColor,
                    icon: const Icon(Icons.delete_sweep_outlined),
                  )
                : TextButton.icon(
                    onPressed: cartNotifier.clear,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Kosongkan'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.dangerColor,
                    ),
                  ),
          if (isBottomSheet)
            IconButton(
              tooltip: 'Tutup',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
      ),
    );

    final emptyState = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.remove_shopping_cart_outlined,
            size: 48,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 10),
          Text(
            'Keranjang masih kosong',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ketuk barang di katalog untuk menambahkan belanjaan.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
        ],
      ),
    );

    Widget buildItem(BuildContext context, int index) {
      final item = items[index];
      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  item.product.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                AppFormatters.rupiah(item.subtotal),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${AppFormatters.rupiah(item.product.sellPrice)} • Stok: ${item.product.stock}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton.outlined(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(Icons.remove, size: 16),
                                    onPressed: () => cartNotifier
                                        .decrementQty(item.product.id),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: Text(
                                      '${item.qty}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  IconButton.filledTonal(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(Icons.add, size: 16),
                                    onPressed: () {
                                      final err = cartNotifier
                                          .incrementQty(item.product.id);
                                      if (err != null) _showSnack(context, err);
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      );
    }

    // Footer Total & Tombol Bayar
    final footer = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Wrap: jika label + nominal tidak muat satu baris,
            // nominal otomatis turun ke baris berikutnya (tidak overflow).
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                const Text(
                  'Total Belanja',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                Text(
                  AppFormatters.rupiah(totalAmount),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              // Tinggi minimum, bukan tinggi tetap: tombol boleh membesar
              // mengikuti skala teks.
              constraints: const BoxConstraints(minHeight: 48),
              child: FilledButton.icon(
                onPressed:
                    items.isEmpty ? null : () => _handleCheckout(context),
                icon: const Icon(Icons.payments_outlined),
                label: const Text(
                  'BAYAR SEKARANG',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    const listPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

    return Material(
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Ruang vertikal sempit (HP landscape / skala teks besar):
          // seluruh panel digulir sebagai satu kesatuan agar tidak overflow.
          final isShort = constraints.maxHeight < 300 * textScale + 60;

          if (isShort) {
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: header),
                const SliverToBoxAdapter(child: Divider(height: 1)),
                if (items.isEmpty)
                  SliverToBoxAdapter(child: emptyState)
                else
                  SliverPadding(
                    padding: listPadding,
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 12),
                      itemBuilder: buildItem,
                    ),
                  ),
                SliverToBoxAdapter(child: footer),
              ],
            );
          }

          return Column(
            children: [
              header,
              const Divider(height: 1),
              Expanded(
                child: items.isEmpty
                    ? SingleChildScrollView(child: Center(child: emptyState))
                    : ListView.separated(
                        padding: listPadding,
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 12),
                        itemBuilder: buildItem,
                      ),
              ),
              footer,
            ],
          );
        },
      ),
    );
  }
}
