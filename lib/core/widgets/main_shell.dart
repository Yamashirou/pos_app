import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_theme.dart';
import '../database/app_database.dart';
import '../../features/inventory/presentation/inventory_screen.dart';

/// Indeks tab aktif (default 1 = Manajemen Stok selama Fase 2; di Fase 3 diubah ke 0 = Kasir)
final mainNavIndexProvider = StateProvider<int>((ref) => 1);

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(mainNavIndexProvider);
    final lowStockCount =
        ref.watch(lowStockProductsStreamProvider).valueOrNull?.length ?? 0;

    const screens = [
      _ModulePlaceholderScreen(
        title: 'Kasir (POS)',
        subtitle:
            'Akan dibangun pada Fase 3: Katalog produk, keranjang belanja, dan transaksi atomik.',
        icon: Icons.point_of_sale,
      ),
      InventoryScreen(),
      _ModulePlaceholderScreen(
        title: 'Riwayat Transaksi',
        subtitle:
            'Akan dibangun pada Fase 4: Daftar struk harian, detail item, dan status sync cloud.',
        icon: Icons.receipt_long,
      ),
      _ModulePlaceholderScreen(
        title: 'Laporan Ringkas',
        subtitle:
            'Akan dibangun pada Fase 4: Ringkasan omzet, estimasi laba kotor, dan 5 produk terlaris.',
        icon: Icons.bar_chart_rounded,
      ),
    ];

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
        final isTablet = constraints.maxWidth >= AppTheme.tabletBreakpoint;

        if (isTablet) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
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
                    const NavigationRailDestination(
                      icon: Icon(Icons.bar_chart_outlined),
                      selectedIcon: Icon(Icons.bar_chart_rounded),
                      label: Text('Laporan'),
                    ),
                  ],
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
              const NavigationDestination(
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart_rounded),
                label: 'Laporan',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ModulePlaceholderScreen extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _ModulePlaceholderScreen({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 64, color: AppTheme.primaryColor),
              const SizedBox(height: 16),
              Text(
                title,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
