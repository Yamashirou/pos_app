import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pos_kelontong/core/database/app_database.dart';
import 'package:pos_kelontong/core/network/api_exceptions.dart';
import 'package:pos_kelontong/features/auth/data/auth_service.dart';
import 'package:pos_kelontong/features/auth/presentation/auth_providers.dart';
import 'package:pos_kelontong/features/auth/presentation/auth_screen.dart';
import 'package:pos_kelontong/features/pos/presentation/pos_providers.dart';
import 'package:pos_kelontong/features/pos/presentation/pos_screen.dart';
import 'package:pos_kelontong/features/pos/presentation/widgets/cart_panel.dart';
import 'package:pos_kelontong/features/sync/presentation/sync_providers.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<AuthSession?> loadSavedSession() async => null;
}

class _PresetAuthNotifier extends AuthNotifier {
  _PresetAuthNotifier(AuthState initial) : super(_FakeAuthService()) {
    state = initial;
  }

  @override
  Future<void> restoreSession() async {}
}

Product _product({
  required String id,
  required String name,
  required int sellPrice,
  required int stock,
}) {
  return Product(
    id: id,
    name: name,
    sku: 'SKU-$id',
    category: 'Sembako',
    buyPrice: sellPrice - 2000,
    sellPrice: sellPrice,
    stock: stock,
    minStockAlert: 5,
    isDeleted: false,
    isSynced: true,
    updatedAt: DateTime(2027, 1, 2),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  testWidgets(
      '8. PosScreen menampilkan produk, menambah ke keranjang, dan menolak produk stok habis',
      (tester) async {
    // Gunakan ukuran HP (< 680px) agar bar keranjang mengambang tampil
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final products = [
      _product(id: '1', name: 'Minyak Goreng 1L', sellPrice: 17500, stock: 4),
      _product(id: '2', name: 'Telur Habis', sellPrice: 28000, stock: 0),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allProductsStreamProvider
              .overrideWith((ref) => Stream.value(products)),
          unsyncedProductsCountProvider.overrideWith((ref) => Stream.value(0)),
          syncProvider
              .overrideWith((ref) => SyncNotifier(ref, isAuthenticated: false)),
        ],
        child: const MaterialApp(home: PosScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Minyak Goreng 1L'), findsOneWidget);
    expect(find.text('Stok Habis'), findsOneWidget);

    await tester.tap(find.text('Minyak Goreng 1L'));
    await tester.pump();
    expect(find.text('1 item di keranjang'), findsOneWidget);

    await tester.tap(find.text('Telur Habis'));
    await tester.pump();
    expect(find.text('Stok Telur Habis sedang habis.'), findsOneWidget);
  });

  testWidgets(
      '9. CartPanel memperbarui total belanja secara reaktif saat tombol + dan - ditekan',
      (tester) async {
    final gula =
        _product(id: 'g1', name: 'Gula Pasir 1Kg', sellPrice: 18000, stock: 5);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cartProvider.overrideWith((ref) {
            final notifier = CartNotifier();
            notifier.addProduct(gula);
            return notifier;
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: CartPanel()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (1)'), findsOneWidget);
    expect(find.text('Gula Pasir 1Kg'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('Keranjang (2)'), findsOneWidget);
    expect(find.text('Rp 36.000'), findsWidgets);

    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(find.text('Keranjang masih kosong'), findsOneWidget);
  });

  testWidgets(
      '10. AuthScreen menampilkan validasi input dan banner error spesifik Sesi Berakhir',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _PresetAuthNotifier(
              const AuthState(
                status: AuthStatus.unauthenticated,
                error: SessionExpiredException(),
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sesi Berakhir'), findsOneWidget);
    expect(find.byIcon(Icons.lock_clock_outlined), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump();
    expect(find.text('Email wajib diisi'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi'), findsOneWidget);
  });
}
