import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_theme.dart';
import '../database/app_database.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/pos/presentation/pos_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';
import '../../features/sync/presentation/sync_providers.dart';

/// Indeks tab aktif (0 = Kasir, 1 = Stok, 2 = Riwayat)
final mainNavIndexProvider = StateProvider<int>((ref) => 0);

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Mengaktifkan auto-sync & pemantau jaringan selama pengguna login
    ref.watch(syncProvider);
    final rawIndex = ref.watch(mainNavIndexProvider);
    final lowStockCount =
        ref.watch(lowStockProductsStreamProvider).valueOrNull?.length ?? 0;

    const screens = [
      PosScreen(),
      InventoryScreen(),
      TransactionsScreen(),
    ];

    final currentIndex = rawIndex.clamp(0, screens.length - 1);

    Widget buildInventoryIcon(bool selected) {
      final icon =
          Icon(selected ? Icons.inventory_2 : Icons.inventory_2_outlined);
      if (lowStockCount <= 0) return icon;
      return Badge(
        label: Text('$lowStockCount'),
        backgroundColor: AppTheme.dangerColor,
        child: icon,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppTheme.tabletBreakpoint;

        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                // Scrollable NavigationRail agar aman di HP landscape & skala teks 150%
                SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: NavigationRail(
                        selectedIndex: currentIndex,
                        labelType: NavigationRailLabelType.all,
                        backgroundColor: Colors.white,
                        onDestinationSelected: (index) {
                          ref.read(mainNavIndexProvider.notifier).state = index;
                        },
                        destinations: [
                          const NavigationRailDestination(
                            icon: Icon(Icons.point_of_sale_outlined),
                            selectedIcon: Icon(Icons.point_of_sale),
                            label: Text('Kasir'),
                          ),
                          NavigationRailDestination(
                            icon: buildInventoryIcon(false),
                            selectedIcon: buildInventoryIcon(true),
                            label: const Text('Stok'),
                          ),
                          const NavigationRailDestination(
                            icon: Icon(Icons.receipt_long_outlined),
                            selectedIcon: Icon(Icons.receipt_long),
                            label: Text('Riwayat'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: IndexedStack(
                    index: currentIndex,
                    children: screens,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(
            index: currentIndex,
            children: screens,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: currentIndex,
            onDestinationSelected: (index) {
              ref.read(mainNavIndexProvider.notifier).state = index;
            },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.point_of_sale_outlined),
                selectedIcon: Icon(Icons.point_of_sale),
                label: 'Kasir',
              ),
              NavigationDestination(
                icon: buildInventoryIcon(false),
                selectedIcon: buildInventoryIcon(true),
                label: 'Stok',
              ),
              const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'Riwayat',
              ),
            ],
          ),
        );
      },
    );
  }
}
