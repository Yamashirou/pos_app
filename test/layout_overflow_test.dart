// Uji tata letak G1: tidak boleh ada overflow di ponsel potret, ponsel
// landscape, dan tablet, pada skala teks 100% / 150% / 200%.
//
// Jalankan:  flutter test test/layout_overflow_test.dart
// Detail lokasi error:  tambahkan  --dart-define=DUMP=true
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pos_kelontong/core/constants/app_theme.dart';
import 'package:pos_kelontong/core/database/app_database.dart';
import 'package:pos_kelontong/core/widgets/main_shell.dart';
import 'package:pos_kelontong/features/inventory/presentation/widgets/product_form_dialog.dart';
import 'package:pos_kelontong/features/inventory/presentation/widgets/restock_dialog.dart';
import 'package:pos_kelontong/features/pos/presentation/pos_providers.dart';
import 'package:pos_kelontong/features/pos/presentation/widgets/cart_panel.dart';
import 'package:pos_kelontong/features/pos/presentation/widgets/checkout_dialog.dart';
import 'package:pos_kelontong/features/pos/presentation/widgets/receipt_dialog.dart';
import 'package:pos_kelontong/features/sync/presentation/sync_providers.dart';

final _products = List.generate(
  8,
  (i) => Product(
    id: 'p$i',
    name: 'Minyak Goreng Sania Pouch 2 Liter Varian $i',
    sku: 'SKU$i',
    category: i.isEven ? 'Sembako' : 'Minuman & Jajanan',
    buyPrice: 30000,
    sellPrice: 1250000 + i,
    stock: i == 0 ? 0 : (i == 1 ? 2 : 40),
    minStockAlert: 5,
    isDeleted: false,
    isSynced: false,
    updatedAt: DateTime(2026, 1, 1),
  ),
);

final _transactions = List.generate(
  3,
  (i) => Transaction(
    id: 't$i',
    invoiceNumber: 'INV-20261229-00$i',
    totalAmount: 12500000,
    totalProfit: 100000,
    paymentAmount: 13000000,
    changeAmount: 500000,
    paymentMethod: i.isEven ? 'Tunai' : 'QRIS',
    paymentStatus: 'Lunas',
    createdAt: DateTime(2026, 12, 29, 10, 30),
    isSynced: false,
  ),
);

const _sizes = {
  'HP potret': Size(360, 740),
  'HP landscape': Size(740, 360),
  'HP landscape kecil': Size(640, 320),
  'HP landscape lebar': Size(860, 380),
  'Tablet': Size(1280, 800),
};

const _scales = [1.0, 1.5, 2.0];

typedef _Action = void Function(BuildContext context);

Future<List<String>> _pumpAndCollect(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required bool withCart,
  bool withHistory = false,
  int tab = 0,
  _Action? action,
}) async {
  final errors = <String>[];
  final oldHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    final full = details.toString();
    if (const bool.fromEnvironment('DUMP')) {
      // ignore: avoid_print
      print('=====FULL=====\n$full');
    }
    final where = RegExp(r'(lib/[^\s:]+\.dart:\d+)')
        .allMatches(full)
        .map((m) => m.group(1))
        .toSet()
        .join(', ');
    errors.add('${details.exceptionAsString().split('\n').first} @ $where');
  };

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;

  final container = ProviderContainer(overrides: [
    allProductsStreamProvider.overrideWith((ref) => Stream.value(_products)),
    lowStockProductsStreamProvider
        .overrideWith((ref) => Stream.value(_products.take(2).toList())),
    allTransactionsStreamProvider.overrideWith((ref) =>
        Stream.value(withHistory ? _transactions : const <Transaction>[])),
    unsyncedProductsCountProvider.overrideWith((ref) => Stream.value(0)),
    syncProvider
        .overrideWith((ref) => SyncNotifier(ref, isAuthenticated: false)),
    mainNavIndexProvider.overrideWith((ref) => tab),
  ]);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const MainShell(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();

  if (withCart) {
    final cart = container.read(cartProvider.notifier);
    for (final p in _products.skip(1).take(4)) {
      cart.addProduct(p);
      cart.addProduct(p);
    }
    await tester.pump();
  }

  if (action != null) {
    action(tester.element(find.byType(MainShell)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  FlutterError.onError = oldHandler;
  await tester.pumpWidget(const SizedBox());
  container.dispose();
  return errors;
}

final _receipt = ReceiptSummary(
  invoiceNumber: 'INV-20261229-0001',
  createdAt: DateTime(2026, 12, 29, 10, 30),
  paymentMethod: 'Tunai',
  totalAmount: 12500000,
  paymentAmount: 13000000,
  changeAmount: 500000,
  items: [
    for (final p in _products.skip(1).take(3)) CartItem(product: p, qty: 3),
  ],
);

final Map<String, _Action> _dialogs = {
  'checkout': (c) => showCheckoutDialog(c),
  'struk': (c) => showReceiptDialog(c, _receipt),
  'tambah barang': (c) => showProductForm(c),
  'edit barang': (c) => showProductForm(c, product: _products[2]),
  'restok': (c) => showRestockDialog(c, _products[2]),
  'bottom sheet keranjang': (c) => showModalBottomSheet<void>(
        context: c,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.78,
          child: const CartPanel(isBottomSheet: true),
        ),
      ),
};

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  for (final entry in _sizes.entries) {
    for (final scale in _scales) {
      final label = '${entry.key} skala ${scale}x';

      for (final tab in [0, 1, 2]) {
        for (final filled in [false, true]) {
          testWidgets('layar tab $tab $label isi=$filled', (tester) async {
            addTearDown(tester.view.reset);
            final errors = await _pumpAndCollect(
              tester,
              size: entry.value,
              scale: scale,
              tab: tab,
              withCart: tab == 0 && filled,
              withHistory: tab == 2 && filled,
            );
            expect(errors, isEmpty, reason: errors.join('\n'));
          });
        }
      }

      for (final dialog in _dialogs.entries) {
        testWidgets('dialog ${dialog.key} $label', (tester) async {
          addTearDown(tester.view.reset);
          final errors = await _pumpAndCollect(
            tester,
            size: entry.value,
            scale: scale,
            withCart: true,
            action: dialog.value,
          );
          expect(errors, isEmpty, reason: errors.join('\n'));
        });
      }
    }
  }
}
