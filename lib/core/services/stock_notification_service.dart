import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../database/app_database.dart';
import 'device_permission_service.dart';

class StockNotificationService {
  static const _channelId = 'low_stock_alerts';
  static const _channelName = 'Peringatan Stok Menipis';
  static const _channelDesc =
      'Notifikasi saat stok barang toko kelontong menyentuh batas minimum.';

  final FlutterLocalNotificationsPlugin _plugin;
  final DevicePermissionService _permissionService;
  bool _initialized = false;

  StockNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    required DevicePermissionService permissionService,
  })  : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
        _permissionService = permissionService;

  Future<bool> _ensureInitialized() async {
    if (!_permissionService.isMobilePlatform) return false;
    if (_initialized) return true;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      );
      await _plugin.initialize(settings);
      _initialized = true;
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Dipanggil saat pengguna menekan ikon lonceng di layar Manajemen Stok
  Future<bool> sendLowStockSummaryWithPrompt(
    BuildContext context,
    List<Product> lowStockItems,
  ) async {
    final perm =
        await _permissionService.ensurePermission(Permission.notification);

    if (perm != DevicePermissionResult.granted) {
      if (context.mounted) {
        await _permissionService.showPermissionFeedback(
          context,
          featureName: 'Notifikasi',
          reason:
              'Izin notifikasi diperlukan untuk mengirim pengingat stok menipis.',
          result: perm,
        );
      }
      return false;
    }

    final ready = await _ensureInitialized();
    if (!ready) {
      if (context.mounted) {
        await _permissionService.showPermissionFeedback(
          context,
          featureName: 'Notifikasi',
          reason: 'Sistem notifikasi tidak tersedia pada perangkat ini.',
          result: DevicePermissionResult.unsupported,
        );
      }
      return false;
    }

    final title = lowStockItems.isEmpty
        ? 'Semua Stok Barang Aman'
        : 'Peringatan: ${lowStockItems.length} Barang Stok Menipis';
    final body = lowStockItems.isEmpty
        ? 'Belum ada barang di bawah batas minimum saat ini.'
        : lowStockItems
            .take(3)
            .map((p) => '${p.name} (sisa ${p.stock})')
            .join(', ');

    try {
      await _plugin.show(
        1001,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Dipanggil otomatis pasca-checkout tanpa mengganggu kasir jika izin ditolak/dicabut
  Future<void> notifyLowStockAfterCheckoutSilently(
    List<Product> lowStockItems,
  ) async {
    if (lowStockItems.isEmpty) return;
    final hasPerm =
        await _permissionService.hasPermissionSilently(Permission.notification);
    if (!hasPerm) return;

    final ready = await _ensureInitialized();
    if (!ready) return;

    final summary = lowStockItems
        .take(3)
        .map((p) => '${p.name} (sisa ${p.stock})')
        .join(', ');

    try {
      await _plugin.show(
        1002,
        'Stok Menipis Setelah Transaksi',
        'Segera kulakan: $summary',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {
      // Tetap hidup walau layanan notifikasi perangkat bermasalah
    }
  }
}

final stockNotificationServiceProvider =
    Provider<StockNotificationService>((ref) {
  return StockNotificationService(
    permissionService: ref.watch(devicePermissionServiceProvider),
  );
});
