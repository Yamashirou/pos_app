import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_providers.dart';
import 'sync_providers.dart';

class SyncStatusButton extends ConsumerWidget {
  const SyncStatusButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(syncProvider);
    final pendingCount =
        ref.watch(unsyncedProductsCountProvider).valueOrNull ?? 0;

    Widget icon;
    if (syncState.isSyncing) {
      icon = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    } else if (!syncState.isOnline) {
      icon = const Icon(Icons.cloud_off_rounded);
    } else if (syncState.lastError != null) {
      icon = const Icon(Icons.sync_problem_rounded, color: Colors.amberAccent);
    } else if (pendingCount > 0) {
      icon = const Icon(Icons.cloud_upload_outlined);
    } else {
      icon = const Icon(Icons.cloud_done_outlined);
    }

    final wrappedIcon = pendingCount > 0 && !syncState.isSyncing
        ? Badge(
            label: Text('$pendingCount'),
            backgroundColor: AppTheme.warningColor,
            child: icon,
          )
        : icon;

    return IconButton(
      tooltip: 'Status Sinkronisasi & Akun',
      onPressed: () {
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          builder: (_) => const _SyncStatusSheet(),
        );
      },
      icon: wrappedIcon,
    );
  }
}

class _SyncStatusSheet extends ConsumerWidget {
  const _SyncStatusSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final syncState = ref.watch(syncProvider);
    final pendingCount =
        ref.watch(unsyncedProductsCountProvider).valueOrNull ?? 0;

    final statusColor = !syncState.isOnline
        ? AppTheme.warningColor
        : (syncState.lastError != null
            ? AppTheme.dangerColor
            : AppTheme.successColor);

    final statusLabel = syncState.isSyncing
        ? 'Sedang menyinkronkan...'
        : (!syncState.isOnline
            ? 'Offline (Mode Lokal Aktif)'
            : (pendingCount > 0
                ? 'Online • $pendingCount perubahan menunggu sync'
                : 'Online • Semua data tersinkronisasi'));

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sync_rounded, color: AppTheme.primaryColor),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sinkronisasi & Akun',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Divider(height: 16),

            // Info Akun & Status Jaringan
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: Colors.teal.shade50,
                child: const Icon(Icons.person_outline,
                    color: AppTheme.primaryColor),
              ),
              title: Text(
                authState.session?.email ?? 'Tidak diketahui',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                statusLabel,
                style:
                    TextStyle(color: statusColor, fontWeight: FontWeight.w600),
              ),
            ),

            if (syncState.lastSyncedAt != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Sinkronisasi terakhir: ${AppFormatters.dateTime(syncState.lastSyncedAt!)} '
                  '(Kirim: ${syncState.lastPushedCount}, Tarik: ${syncState.lastPulledCount})',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),
              ),

            // Banner Error Spesifik jika sinkronisasi gagal
            if (syncState.lastError != null) ...[
              _SyncErrorBox(error: syncState.lastError!),
              const SizedBox(height: 14),
            ],

            SizedBox(
              height: 46,
              child: FilledButton.icon(
                onPressed: syncState.isSyncing
                    ? null
                    : () async {
                        final ok =
                            await ref.read(syncProvider.notifier).syncNow();
                        if (ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sinkronisasi ke server berhasil.'),
                              backgroundColor: AppTheme.successColor,
                            ),
                          );
                        }
                      },
                icon: syncState.isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_sync_outlined),
                label: const Text('Sinkronkan Sekarang'),
              ),
            ),

            // Tombol Uji Khusus Debug untuk Verifikasi Gate 2 (Token Dirusak Sengaja)
            if (kDebugMode) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: syncState.isSyncing
                    ? null
                    : () async {
                        await ref
                            .read(authProvider.notifier)
                            .corruptTokenForTesting();
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                        await ref.read(syncProvider.notifier).syncNow();
                      },
                icon: const Icon(Icons.bug_report_outlined, size: 18),
                label: const Text('Uji Token Rusak (Simulasi Sesi Berakhir)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.purple.shade800,
                ),
              ),
            ],

            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () async {
                Navigator.of(context).pop();
                await ref.read(authProvider.notifier).signOut();
              },
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Keluar dari Akun'),
              style:
                  TextButton.styleFrom(foregroundColor: AppTheme.dangerColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncErrorBox extends StatelessWidget {
  final ApiException error;

  const _SyncErrorBox({required this.error});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color bg, Color border, Color fg) =
        switch (error.kind) {
      ApiErrorKind.noNetwork => (
          Icons.wifi_off_rounded,
          Colors.orange.shade50,
          Colors.orange.shade300,
          Colors.orange.shade900,
        ),
      ApiErrorKind.sessionExpired => (
          Icons.lock_clock_outlined,
          Colors.purple.shade50,
          Colors.purple.shade300,
          Colors.purple.shade900,
        ),
      ApiErrorKind.dataRejected => (
          Icons.error_outline_rounded,
          Colors.red.shade50,
          Colors.red.shade300,
          Colors.red.shade900,
        ),
      ApiErrorKind.serverError => (
          Icons.cloud_off_rounded,
          Colors.blueGrey.shade50,
          Colors.blueGrey.shade300,
          Colors.blueGrey.shade900,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error.title,
                  style: TextStyle(fontWeight: FontWeight.bold, color: fg),
                ),
                const SizedBox(height: 2),
                Text(
                  error.message,
                  style: TextStyle(fontSize: 12.5, color: fg),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
