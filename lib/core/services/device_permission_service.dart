import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

enum DevicePermissionResult {
  granted,
  denied,
  permanentlyDenied,
  unsupported,
}

class DevicePermissionService {
  bool get isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<DevicePermissionResult> ensurePermission(Permission permission) async {
    if (!isMobilePlatform) {
      return DevicePermissionResult.unsupported;
    }

    try {
      var status = await permission.status;
      if (status.isGranted || status.isLimited) {
        return DevicePermissionResult.granted;
      }
      if (status.isPermanentlyDenied || status.isRestricted) {
        return DevicePermissionResult.permanentlyDenied;
      }

      status = await permission.request();
      if (status.isGranted || status.isLimited) {
        return DevicePermissionResult.granted;
      }
      if (status.isPermanentlyDenied || status.isRestricted) {
        return DevicePermissionResult.permanentlyDenied;
      }
      return DevicePermissionResult.denied;
    } on MissingPluginException {
      return DevicePermissionResult.unsupported;
    } on UnsupportedError {
      return DevicePermissionResult.unsupported;
    } catch (_) {
      return DevicePermissionResult.unsupported;
    }
  }

  Future<bool> hasPermissionSilently(Permission permission) async {
    if (!isMobilePlatform) return false;
    try {
      final status = await permission.status;
      return status.isGranted || status.isLimited;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openSystemSettings() async {
    if (!isMobilePlatform) return false;
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }

  Future<void> showPermissionFeedback(
    BuildContext context, {
    required String featureName,
    required String reason,
    required DevicePermissionResult result,
  }) async {
    if (!context.mounted) return;

    final (String title, String body, bool canOpenSettings) = switch (result) {
      DevicePermissionResult.denied => (
          'Izin $featureName Ditolak',
          '$reason Aplikasi tetap bisa dipakai secara normal tanpa fitur ini.',
          false,
        ),
      DevicePermissionResult.permanentlyDenied => (
          'Izin $featureName Dinonaktifkan',
          '$reason Izin sebelumnya ditolak atau dicabut dari pengaturan perangkat. '
              'Aktifkan kembali di Pengaturan jika ingin menggunakannya.',
          true,
        ),
      DevicePermissionResult.unsupported => (
          'Perangkat Tidak Mendukung $featureName',
          'Perangkat atau platform ini tidak mendukung fitur $featureName. '
              'Anda tetap dapat menjalankan kasir dan mengelola stok secara manual.',
          false,
        ),
      DevicePermissionResult.granted => ('', '', false),
    };

    if (title.isEmpty) return;

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
          if (canOpenSettings)
            FilledButton.icon(
              onPressed: () async {
                Navigator.of(context).pop();
                await openSystemSettings();
              },
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('Buka Pengaturan'),
            ),
        ],
      ),
    );
  }
}

final devicePermissionServiceProvider =
    Provider<DevicePermissionService>((ref) {
  return DevicePermissionService();
});
