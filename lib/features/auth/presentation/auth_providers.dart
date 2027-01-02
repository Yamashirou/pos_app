import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exceptions.dart';
import '../data/auth_service.dart';

enum AuthStatus { loading, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final AuthSession? session;
  final bool isSubmitting;
  final ApiException? error;
  final bool sessionExpiredNotice;

  const AuthState({
    required this.status,
    this.session,
    this.isSubmitting = false,
    this.error,
    this.sessionExpiredNotice = false,
  });

  const AuthState.loading() : this(status: AuthStatus.loading);

  AuthState copyWith({
    AuthStatus? status,
    AuthSession? session,
    bool clearSession = false,
    bool? isSubmitting,
    ApiException? error,
    bool clearError = false,
    bool? sessionExpiredNotice,
  }) {
    return AuthState(
      status: status ?? this.status,
      session: clearSession ? null : (session ?? this.session),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: clearError ? null : (error ?? this.error),
      sessionExpiredNotice: sessionExpiredNotice ?? this.sessionExpiredNotice,
    );
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthService _service;

  AuthNotifier(this._service) : super(const AuthState.loading()) {
    restoreSession();
  }

  /// Dipanggil saat aplikasi dibuka: cek token di secure storage (aman saat offline)
  Future<void> restoreSession() async {
    final saved = await _service.loadSavedSession();
    if (saved != null) {
      state = AuthState(
        status: AuthStatus.authenticated,
        session: saved,
      );
    } else {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<bool> signIn(String email, String password) async {
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      sessionExpiredNotice: false,
    );
    try {
      final session = await _service.signIn(email: email, password: password);
      state = AuthState(
        status: AuthStatus.authenticated,
        session: session,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        error: e,
      );
      return false;
    }
  }

  Future<bool> signUp(String email, String password) async {
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      sessionExpiredNotice: false,
    );
    try {
      final session = await _service.signUp(email: email, password: password);
      state = AuthState(
        status: AuthStatus.authenticated,
        session: session,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        error: e,
      );
      return false;
    }
  }

  Future<void> signOut() async {
    await _service.signOut();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Dipanggil oleh SyncService saat server mengembalikan 401 (token rusak/kedaluwarsa)
  Future<void> handleSessionExpired() async {
    await _service.clearLocalSession();
    state = const AuthState(
      status: AuthStatus.unauthenticated,
      sessionExpiredNotice: true,
      error: SessionExpiredException(),
    );
  }

  /// Helper uji G2: rusakkan token di secure storage & perbarui state lokal
  Future<void> corruptTokenForTesting() async {
    await _service.corruptTokenForTesting();
    final updated = await _service.loadSavedSession();
    if (updated != null) {
      state = state.copyWith(session: updated);
    }
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(authServiceProvider));
});