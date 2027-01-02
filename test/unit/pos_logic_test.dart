import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pos_kelontong/core/database/app_database.dart';
import 'package:pos_kelontong/core/network/api_exceptions.dart';
import 'package:pos_kelontong/core/utils/csv_export_formatter.dart';
import 'package:pos_kelontong/features/inventory/presentation/inventory_providers.dart';
import 'package:pos_kelontong/features/pos/domain/pos_validators.dart';
import 'package:pos_kelontong/features/pos/presentation/pos_providers.dart';

Product _makeProduct({
  required String id,
  required String name,
  String? sku,
  String category = 'Sembako',
  int buyPrice = 10000,
  int sellPrice = 12000,
  int stock = 10,
  int minStockAlert = 5,
}) {
  return Product(
    id: id,
    name: name,
    sku: sku,
    category: category,
    buyPrice: buyPrice,
    sellPrice: sellPrice,
    stock: stock,
    minStockAlert: minStockAlert,
    isDeleted: false,
    isSynced: true,
    updatedAt: DateTime(2027, 1, 2),
  );
}

void main() {
  group('Logika Keranjang Kasir (CartNotifier)', () {
    test(
        '1. Menghitung subtotal & laba kotor akurat dan menolak barang stok habis',
        () {
      final notifier = CartNotifier();
      final minyak = _makeProduct(
        id: 'p1',
        name: 'Minyak 1L',
        buyPrice: 15500,
        sellPrice: 17500,
        stock: 5,
      );
      final habis = _makeProduct(id: 'p2', name: 'Telur', stock: 0);

      expect(notifier.addProduct(minyak), isNull);
      expect(notifier.addProduct(minyak), isNull);
      expect(notifier.addProduct(habis), isNotNull);

      expect(notifier.state.length, 1);
      expect(notifier.state.first.qty, 2);
      expect(notifier.state.first.subtotal, 35000);
      expect(notifier.state.first.profit, 4000);
    });

    test(
        '2. Mencegah kuantitas melebihi stok dan menghapus item saat decrement dari 1',
        () {
      final notifier = CartNotifier();
      final gula = _makeProduct(id: 'p1', name: 'Gula 1Kg', stock: 2);

      expect(notifier.addProduct(gula), isNull);
      expect(notifier.incrementQty('p1'), isNull);
      expect(notifier.incrementQty('p1'), contains('hanya tersisa 2'));
      expect(notifier.state.first.qty, 2);

      notifier.decrementQty('p1');
      expect(notifier.state.first.qty, 1);
      notifier.decrementQty('p1');
      expect(notifier.state, isEmpty);
    });

    test(
        '3. refreshProducts menyesuaikan qty keranjang jika stok berkurang atau produk dihapus',
        () {
      final notifier = CartNotifier();
      final beras = _makeProduct(id: 'p1', name: 'Beras 5Kg', stock: 10);
      final kopi = _makeProduct(id: 'p2', name: 'Kopi Sachet', stock: 5);

      notifier.addProduct(beras);
      notifier.addProduct(beras);
      notifier.addProduct(beras);
      notifier.addProduct(kopi);

      notifier.refreshProducts([beras.copyWith(stock: 2)]);

      expect(notifier.state.length, 1);
      expect(notifier.state.first.product.id, 'p1');
      expect(notifier.state.first.qty, 2);
    });
  });

  group('Penyaringan Inventaris & Validasi Kasir', () {
    test(
        '4. filteredInventoryProductsProvider menyaring kata kunci, kategori, dan stok tipis',
        () async {
      final sampleProducts = [
        _makeProduct(
            id: '1',
            name: 'Minyak Goreng 1L',
            sku: 'SMB-001',
            category: 'Sembako',
            stock: 3,
            minStockAlert: 5),
        _makeProduct(
            id: '2',
            name: 'Beras 5Kg',
            sku: 'SMB-002',
            category: 'Sembako',
            stock: 12,
            minStockAlert: 3),
        _makeProduct(
            id: '3',
            name: 'Kopi Kapal Api',
            sku: 'MNM-001',
            category: 'Minuman',
            stock: 4,
            minStockAlert: 10),
      ];

      final container = ProviderContainer(
        overrides: [
          allProductsStreamProvider
              .overrideWith((ref) => Stream.value(sampleProducts)),
        ],
      );
      addTearDown(container.dispose);

      await container.read(allProductsStreamProvider.future);

      container.read(inventoryLowStockOnlyProvider.notifier).state = true;
      var filtered =
          container.read(filteredInventoryProductsProvider).valueOrNull!;
      expect(filtered.map((p) => p.id), ['1', '3']);

      container.read(inventorySelectedCategoryProvider.notifier).state =
          'Sembako';
      filtered = container.read(filteredInventoryProductsProvider).valueOrNull!;
      expect(filtered.map((p) => p.id), ['1']);

      container.read(inventoryLowStockOnlyProvider.notifier).state = false;
      container.read(inventorySelectedCategoryProvider.notifier).state =
          'Semua';
      container.read(inventorySearchQueryProvider.notifier).state = 'mnm-001';
      filtered = container.read(filteredInventoryProductsProvider).valueOrNull!;
      expect(filtered.map((p) => p.id), ['3']);
    });

    test(
        '5. PosValidators mencocokkan barcode SKU dan memvalidasi pembayaran Tunai/QRIS',
        () {
      final list = [
        _makeProduct(id: '1', name: 'Indomie', sku: '8998866200578')
      ];

      expect(PosValidators.findProductBySku(list, ' 8998866200578 ')?.id, '1');
      expect(PosValidators.findProductBySku(list, 'TIDAK-ADA'), isNull);

      final kurang = PosValidators.validatePayment(
        totalAmount: 25000,
        paymentAmount: 20000,
        paymentMethod: 'Tunai',
      );
      expect(kurang.isValid, isFalse);
      expect(kurang.shortageAmount, 5000);

      final pas = PosValidators.validatePayment(
        totalAmount: 25000,
        paymentAmount: 50000,
        paymentMethod: 'Tunai',
      );
      expect(pas.isValid, isTrue);
      expect(pas.changeAmount, 25000);

      final qris = PosValidators.validatePayment(
        totalAmount: 25000,
        paymentAmount: 25000,
        paymentMethod: 'QRIS',
      );
      expect(qris.isValid, isTrue);
      expect(qris.changeAmount, 0);
    });
  });

  group('Klasifikasi Error & Ekspor CSV', () {
    test(
        '6. ApiErrorParser membedakan NoNetwork, SessionExpired (401), DataRejected (400), dan ServerError (503)',
        () {
      final noNet = ApiErrorParser.fromException(
          const SocketException('No route to host'));
      expect(noNet, isA<NoNetworkException>());

      final expired = ApiErrorParser.fromResponse(
        http.Response('{"message":"JWT expired"}', 401),
      );
      expect(expired, isA<SessionExpiredException>());

      final rejected = ApiErrorParser.fromResponse(
        http.Response('{"error_description":"Invalid login credentials"}', 400),
        isAuthEndpoint: true,
      );
      expect(rejected, isA<DataRejectedException>());
      expect(rejected.message, contains('Email atau kata sandi salah'));

      final serverErr = ApiErrorParser.fromResponse(
        http.Response('Internal Server Error', 503),
      );
      expect(serverErr, isA<ServerFailureException>());
    });

    test(
        '7. CsvExportFormatter mengamankan koma/kutip CSV dan menandai status stok Habis/Menipis',
        () {
      final items = [
        _makeProduct(
          id: '1',
          name: 'Minyak Goreng, "Premium" 1L',
          sku: 'SMB-001',
          buyPrice: 15500,
          sellPrice: 17500,
          stock: 3,
          minStockAlert: 5,
        ),
        _makeProduct(
          id: '2',
          name: 'Telur Ayam',
          sku: null,
          buyPrice: 25000,
          sellPrice: 28000,
          stock: 0,
          minStockAlert: 5,
        ),
      ];

      final csv = CsvExportFormatter.buildProductsCsv(items);

      expect(csv, contains('SKU,Nama Barang,Kategori'));
      expect(csv, contains('"Minyak Goreng, ""Premium"" 1L"'));
      expect(csv, contains(',Menipis'));
      expect(csv, contains('-,Telur Ayam,'));
      expect(csv, contains(',Habis'));
    });
  });
}
