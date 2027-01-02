import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/api_exceptions.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/products_rest_service.dart';

class SyncState {
  final bool isOnline;
  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final int lastPushedCount;
  final int lastPulledCount;
  final ApiException? lastError;

  const SyncState({
    this.isOnline = true,
    this.isSyncing = false,
    this.lastSyncedAt,
    this.lastPushedCount = 0,
    this.lastPulledCount = 0,
    this.lastError,
  });

  SyncState copyWith({
    bool? isOnline,
    bool? isSyncing,
    DateTime? lastSyncedAt,
    int? lastPushedCount,
    int? lastPulledCount,
    ApiException? lastError,
    bool clearError = false,
  }) {
    return SyncState(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastPushedCount: lastPushedCount ?? this.lastPushedCount,
      lastPulledCount: lastPulledCount ?? this.lastPulledCount,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final productsRestServiceProvider = Provider<ProductsRestService>((ref) {
  return ProductsRestService();
});

class SyncNotifier extends StateNotifier<SyncState> {
  final Ref _ref;
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  SyncNotifier(
    this._ref, {
    required bool isAuthenticated,
    Connectivity? connectivity,
  })  : _connectivity = connectivity ?? Connectivity(),
        super(const SyncState()) {
    if (isAuthenticated) {
      _initConnectivityWatcher();
    }
  }

  bool _hasActiveNetwork(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  Future<void> _initConnectivityWatcher() async {
    try {
      final initial = await _connectivity.checkConnectivity();
      final online = _hasActiveNetwork(initial);
      if (!mounted) return;
      state = state.copyWith(isOnline: online);

      if (online) {
        unawaited(syncNow(isAuto: true));
      }

      _connectivitySub = _connectivity.onConnectivityChanged.listen((results) {
        final nowOnline = _hasActiveNetwork(results);
        final wasOffline = !state.isOnline;
        if (!mounted) return;

        state = state.copyWith(
          isOnline: nowOnline,
          clearError: nowOnline,
        );

        // Saat mode pesawat dimatikan & jaringan kembali aktif -> otomatis sync
        if (nowOnline && wasOffline) {
          Future<void>.delayed(const Duration(seconds: 1), () {
            if (mounted && state.isOnline) {
              syncNow(isAuto: true);
            }
          });
        }
      });
    } catch (_) {
      // Tetap hidup jika plugin connectivity tidak didukung di platform tertentu
    }
  }

  Future<bool> syncNow({bool isAuto = false}) async {
    if (state.isSyncing) return false;

    final session = _ref.read(authProvider).session;
    if (session == null) return false;

    // Cek jaringan lebih dulu
    try {
      final current = await _connectivity.checkConnectivity();
      final online = _hasActiveNetwork(current);
      if (!online) {
        state = state.copyWith(
          isOnline: false,
          isSyncing: false,
          lastError: isAuto ? null : const NoNetworkException(),
        );
        return false;
      }
      state = state.copyWith(isOnline: true);
    } catch (_) {
      // Lanjut coba request HTTP
    }

    state = state.copyWith(isSyncing: true, clearError: true);

    try {
      final db = _ref.read(appDatabaseProvider);
      final api = _ref.read(productsRestServiceProvider);

      // 1. PUSH: Kirim semua perubahan lokal (POST untuk tambah/ubah, DELETE untuk hapus)
      final unsynced = await db.getUnsyncedProducts();
      var pushedCount = 0;

      for (final product in unsynced) {
        if (product.isDeleted) {
          await api.deleteProduct(session, product.id);
        } else {
          await api.upsertProduct(session, product);
        }
        await db.markProductSynced(product.id);
        pushedCount++;
      }

      // 2. PULL: Tarik data terbaru dari server (GET) dan gabungkan ke SQLite
      final remoteProducts = await api.fetchProducts(session);
      await db.mergeRemoteProducts(remoteProducts);

      if (!mounted) return true;
      state = state.copyWith(
        isSyncing: false,
        isOnline: true,
        lastSyncedAt: DateTime.now(),
        lastPushedCount: pushedCount,
        lastPulledCount: remoteProducts.length,
        clearError: true,
      );
      return true;
    } on SessionExpiredException catch (e) {
      // Token rusak / kedaluwarsa -> arahkan ke Login dengan pesan spesifik "Sesi Berakhir"
      if (mounted) {
        state = state.copyWith(isSyncing: false, lastError: e);
      }
      await _ref.read(authProvider.notifier).handleSessionExpired();
      return false;
    } on ApiException catch (e) {
      if (mounted) {
        state = state.copyWith(
          isSyncing: false,
          isOnline: e.kind != ApiErrorKind.noNetwork ? state.isOnline : false,
          lastError: e,
        );
      }
      return false;
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }
}

final syncProvider = StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  final userId = ref.watch(authProvider.select((s) => s.session?.userId));
  return SyncNotifier(ref, isAuthenticated: userId != null);
});
