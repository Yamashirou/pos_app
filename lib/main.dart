import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:uuid/uuid.dart';

import 'core/constants/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/utils/formatters.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Wajib agar format tanggal Indonesia ('id_ID') berjalan tanpa error
  await initializeDateFormatting('id_ID', null);

  final database = AppDatabase();
  await database.seedInitialWarungDataIfEmpty();

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
      ],
      child: const PosKelontongApp(),
    ),
  );
}

class PosKelontongApp extends StatelessWidget {
  const PosKelontongApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS Toko Kelontong',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const PhaseOneVerificationScreen(),
    );
  }
}

class PhaseOneVerificationScreen extends ConsumerWidget {
  const PhaseOneVerificationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(allProductsStreamProvider);
    final lowStockAsync = ref.watch(lowStockProductsStreamProvider);
    final db = ref.read(appDatabaseProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fase 1: Verifikasi SQLite & Stok'),
      ),
      body: Column(
        children: [
          // Banner Peringatan Stok Menipis (Reaktif otomatis)
          lowStockAsync.when(
            data: (lowItems) {
              if (lowItems.isEmpty) return const SizedBox.shrink();
              return Container(
                width: double.infinity,
                color: Colors.red.shade50,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: AppTheme.dangerColor),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Perhatian: ${lowItems.length} barang stoknya menipis dan perlu kulakan!',
                        style: const TextStyle(
                          color: AppTheme.dangerColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),

          // Daftar Produk Reaktif dari SQLite Lokal
          Expanded(
            child: productsAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return const Center(child: Text('Belum ada data barang.'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final product = items[index];
                    final isLow = product.stock <= product.minStockAlert;
                    final profit = product.sellPrice - product.buyPrice;

                    return Card(
                      color: Colors.white,
                      elevation: 0.5,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade200),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${product.category} • Modal ${AppFormatters.rupiah(product.buyPrice)}',
                                    style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 12),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Jual: ${AppFormatters.rupiah(product.sellPrice)} (Laba: ${AppFormatters.rupiah(profit)})',
                                    style: const TextStyle(
                                      color: AppTheme.primaryColor,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Indikator Stok & Tombol Uji Tulis (-1 / +5)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isLow
                                        ? Colors.red.shade50
                                        : Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    isLow
                                        ? 'Tipis: ${product.stock}'
                                        : 'Stok: ${product.stock}',
                                    style: TextStyle(
                                      color: isLow
                                          ? AppTheme.dangerColor
                                          : AppTheme.successColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton.outlined(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.remove, size: 16),
                                      tooltip: 'Kurangi 1 stok',
                                      onPressed: product.stock > 0
                                          ? () => db.adjustStock(product.id, -1)
                                          : null,
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton.filledTonal(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.add, size: 16),
                                      tooltip: 'Restock +5',
                                      onPressed: () =>
                                          db.adjustStock(product.id, 5),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error database: $err')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Tes Tambah Barang'),
        onPressed: () async {
          final id = const Uuid().v4();
          await db.upsertProduct(
            ProductsCompanion.insert(
              id: id,
              name: 'Telur Ayam 1/4 Kg',
              category: const drift.Value('Sembako'),
              buyPrice: 6500,
              sellPrice: 8000,
              stock: const drift.Value(2),
              minStockAlert: const drift.Value(5),
            ),
          );
        },
      ),
    );
  }
}
