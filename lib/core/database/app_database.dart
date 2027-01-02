import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

// ============================================================================
// 1. TABEL PRODUK (INVENTARIS TOKO KELONTONG)
// ============================================================================
class Products extends Table {
  TextColumn get id => text()(); // UUID v4
  TextColumn get name => text().withLength(min: 1, max: 150)();
  TextColumn get sku => text().nullable()();
  TextColumn get category => text().withDefault(const Constant('Sembako'))();

  IntColumn get buyPrice => integer()(); // Harga modal (Rp)
  IntColumn get sellPrice => integer()(); // Harga jual (Rp)
  IntColumn get stock => integer().withDefault(const Constant(0))();
  IntColumn get minStockAlert => integer().withDefault(const Constant(5))();

  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// 2. TABEL TRANSAKSI (HEADER STRUK)
// ============================================================================
class Transactions extends Table {
  TextColumn get id => text()(); // UUID v4
  TextColumn get invoiceNumber => text()();

  IntColumn get totalAmount => integer()(); // Total belanja (Rp)
  IntColumn get totalProfit => integer()(); // Laba kotor struk (Rp)
  IntColumn get paymentAmount => integer()(); // Uang dibayarkan (Rp)
  IntColumn get changeAmount => integer()(); // Uang kembalian (Rp)

  TextColumn get paymentMethod => text().withDefault(const Constant('Tunai'))();
  TextColumn get paymentStatus => text().withDefault(const Constant('Lunas'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// 3. TABEL DETAIL BARANG PER TRANSAKSI (SNAPSHOT HARGA & NAMA)
// ============================================================================
class TransactionItems extends Table {
  TextColumn get id => text()(); // UUID v4
  TextColumn get transactionId =>
      text().references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get productId => text().references(Products, #id)();

  TextColumn get productNameSnapshot => text()();
  IntColumn get buyPriceSnapshot => integer()();
  IntColumn get sellPriceSnapshot => integer()();

  IntColumn get qty => integer()();
  IntColumn get subtotal => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// KONFIGURASI DATABASE UTAMA & OPERASI INTI
// ============================================================================
@DriftDatabase(tables: [Products, Transactions, TransactionItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // Constructor tambahan khusus untuk kebutuhan Unit Test di memori (Fase 5)
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  // --- A. OPERASI BACA & TULIS INVENTARIS ---

  /// Stream semua barang aktif (otomatis memperbarui UI saat ada perubahan)
  Stream<List<Product>> watchAllProducts() {
    return (select(products)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  /// Stream barang yang stoknya menipis (stock <= minStockAlert)
  Stream<List<Product>> watchLowStockProducts() {
    return (select(products)
          ..where((t) =>
              t.isDeleted.equals(false) &
              t.stock.isSmallerOrEqual(t.minStockAlert))
          ..orderBy([(t) => OrderingTerm.asc(t.stock)]))
        .watch();
  }

  /// Tambah barang baru atau perbarui barang lama
  Future<void> upsertProduct(ProductsCompanion entry) async {
    await into(products).insertOnConflictUpdate(entry);
  }

  /// Penyesuaian stok cepat (Restock + atau koreksi -)
  Future<void> adjustStock(String productId, int delta) async {
    await transaction(() async {
      final current = await (select(products)
            ..where((t) => t.id.equals(productId)))
          .getSingle();

      final updatedStock = (current.stock + delta).clamp(0, 999999);
      await (update(products)..where((t) => t.id.equals(productId))).write(
        ProductsCompanion(
          stock: Value(updatedStock),
          isSynced: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Soft delete agar riwayat transaksi lama tidak rusak
  Future<void> softDeleteProduct(String productId) async {
    await (update(products)..where((t) => t.id.equals(productId))).write(
      ProductsCompanion(
        isDeleted: const Value(true),
        isSynced: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  // --- B. OPERASI TRANSAKSI KASIR ATOMIK (ACID) ---

  Future<void> processCheckout({
    required TransactionsCompanion transactionData,
    required List<TransactionItemsCompanion> itemsData,
  }) async {
    await transaction(() async {
      // 1. Simpan header transaksi
      await into(transactions).insert(transactionData);

      // 2. Simpan detail item & kurangi stok setiap produk secara atomik
      for (final item in itemsData) {
        await into(transactionItems).insert(item);

        final prodId = item.productId.value;
        final qty = item.qty.value;

        final current = await (select(products)
              ..where((t) => t.id.equals(prodId)))
            .getSingle();

        if (current.stock < qty) {
          throw Exception(
            'Stok ${current.name} tidak mencukupi (tersisa ${current.stock}).',
          );
        }

        await (update(products)..where((t) => t.id.equals(prodId))).write(
          ProductsCompanion(
            stock: Value(current.stock - qty),
            isSynced: const Value(false),
            updatedAt: Value(DateTime.now()),
          ),
        );
      }
    });
  }

  // --- B2. OPERASI BACA RIWAYAT TRANSAKSI ---

  /// Stream seluruh transaksi dari yang paling baru
  Stream<List<Transaction>> watchAllTransactions() {
    return (select(transactions)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Ambil rincian barang untuk satu transaksi
  Future<List<TransactionItem>> getItemsByTransactionId(String txId) {
    return (select(transactionItems)
          ..where((t) => t.transactionId.equals(txId)))
        .get();
  }

  // --- B3. OPERASI ANTREAN SINKRONISASI (OFFLINE-FIRST G2) ---

  /// Ambil semua produk yang belum tersinkronisasi (termasuk yang baru di-soft-delete)
  Future<List<Product>> getUnsyncedProducts() {
    return (select(products)..where((t) => t.isSynced.equals(false))).get();
  }

  /// Tandai satu produk sudah berhasil tersinkronisasi ke server
  Future<void> markProductSynced(String productId) async {
    await (update(products)..where((t) => t.id.equals(productId))).write(
      const ProductsCompanion(isSynced: Value(true)),
    );
  }

  /// Gabungkan data dari server ke SQLite tanpa menimpa perubahan lokal yang belum sync
  Future<void> mergeRemoteProducts(List<ProductsCompanion> remoteItems) async {
    await transaction(() async {
      final unsyncedIds =
          (await getUnsyncedProducts()).map((p) => p.id).toSet();
      for (final item in remoteItems) {
        if (unsyncedIds.contains(item.id.value)) continue;
        await into(products).insertOnConflictUpdate(item);
      }
    });
  }

  /// Stream jumlah perubahan produk yang masih menunggu koneksi internet
  Stream<int> watchUnsyncedProductsCount() {
    return (select(products)..where((t) => t.isSynced.equals(false)))
        .watch()
        .map((rows) => rows.length);
  }

  // --- C. SEED DATA AWAL BARANG TOKO KELONTONG ---

  Future<void> seedInitialWarungDataIfEmpty() async {
    final existing = await select(products).get();
    if (existing.isNotEmpty) return;

    const uuid = Uuid();
    final samples = [
      ProductsCompanion.insert(
        id: uuid.v4(),
        name: 'Indomie Goreng 85g',
        sku: const Value('MIE-001'),
        category: const Value('Mie Instan'),
        buyPrice: 2800,
        sellPrice: 3500,
        stock: const Value(40),
        minStockAlert: const Value(10),
      ),
      ProductsCompanion.insert(
        id: uuid.v4(),
        name: 'Minyak Goreng Kemasan 1L',
        sku: const Value('SMB-001'),
        category: const Value('Sembako'),
        buyPrice: 15500,
        sellPrice: 17500,
        stock: const Value(
            4), // Stok < minStockAlert (5) -> memicu peringatan merah
        minStockAlert: const Value(5),
      ),
      ProductsCompanion.insert(
        id: uuid.v4(),
        name: 'Beras Medium 5 Kg',
        sku: const Value('SMB-002'),
        category: const Value('Sembako'),
        buyPrice: 62000,
        sellPrice: 68000,
        stock: const Value(12),
        minStockAlert: const Value(3),
      ),
      ProductsCompanion.insert(
        id: uuid.v4(),
        name: 'Gula Pasir Putih 1 Kg',
        sku: const Value('SMB-003'),
        category: const Value('Sembako'),
        buyPrice: 16000,
        sellPrice: 18000,
        stock: const Value(
            3), // Stok < minStockAlert (5) -> memicu peringatan merah
        minStockAlert: const Value(5),
      ),
      ProductsCompanion.insert(
        id: uuid.v4(),
        name: 'Kopi Kapal Api Special Mix',
        sku: const Value('MNM-001'),
        category: const Value('Minuman'),
        buyPrice: 1200,
        sellPrice: 2000,
        stock: const Value(30),
        minStockAlert: const Value(10),
      ),
    ];

    await batch((b) => b.insertAll(products, samples));
  }
}

// Koneksi file SQLite di penyimpanan internal perangkat
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'pos_kelontong_db.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

// ============================================================================
// RIVERPOD PROVIDERS (AKSES GLOBAL DATABASE & STREAM REAKTIF)
// ============================================================================

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

final allProductsStreamProvider = StreamProvider<List<Product>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllProducts();
});

final lowStockProductsStreamProvider = StreamProvider<List<Product>>((ref) {
  return ref.watch(appDatabaseProvider).watchLowStockProducts();
});

final allTransactionsStreamProvider = StreamProvider<List<Transaction>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllTransactions();
});

final unsyncedProductsCountProvider = StreamProvider<int>((ref) {
  return ref.watch(appDatabaseProvider).watchUnsyncedProductsCount();
});
