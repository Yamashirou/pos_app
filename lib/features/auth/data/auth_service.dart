import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exceptions.dart';

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final String userId;
  final String email;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.email,
  });
}

class AuthService {
  static const _kAccessToken = 'auth_access_token';
  static const _kRefreshToken = 'auth_refresh_token';
  static const _kUserId = 'auth_user_id';
  static const _kEmail = 'auth_email';

  static const _timeout = Duration(seconds: 12);

  final http.Client _client;
  final FlutterSecureStorage _storage;

  AuthService({
    http.Client? client,
    FlutterSecureStorage? storage,
  })  : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  Map<String, String> _baseHeaders({String? bearerToken}) {
    final headers = <String, String>{
      'apikey': AppConfig.supabaseAnonKey,
      'Content-Type': 'application/json',
    };
    if (bearerToken != null && bearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $bearerToken';
    }
    return headers;
  }

  void _ensureConfigured() {
    if (!AppConfig.isConfigured) {
      throw const NoNetworkException(
        'Konfigurasi server belum diisi. Jalankan aplikasi dengan '
        '--dart-define-from-file=env.json',
      );
    }
  }

  /// Baca sesi tersimpan secara lokal (bisa jalan 100% saat mode pesawat)
  Future<AuthSession?> loadSavedSession() async {
    final token = await _storage.read(key: _kAccessToken);
    final userId = await _storage.read(key: _kUserId);
    final email = await _storage.read(key: _kEmail);
    final refreshToken = await _storage.read(key: _kRefreshToken) ?? '';

    if (token == null || token.isEmpty || userId == null || userId.isEmpty) {
      return null;
    }

    return AuthSession(
      accessToken: token,
      refreshToken: refreshToken,
      userId: userId,
      email: email ?? '',
    );
  }

  Future<void> _saveSession(AuthSession session) async {
    await _storage.write(key: _kAccessToken, value: session.accessToken);
    await _storage.write(key: _kRefreshToken, value: session.refreshToken);
    await _storage.write(key: _kUserId, value: session.userId);
    await _storage.write(key: _kEmail, value: session.email);
  }

  Future<void> clearLocalSession() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kUserId);
    await _storage.delete(key: _kEmail);
  }

  /// Khusus pengujian G2: merusak token secara sengaja agar memicu 401 SessionExpired
  Future<void> corruptTokenForTesting() async {
    await _storage.write(
      key: _kAccessToken,
      value: 'token.rusak.sengaja.untuk.uji.g2',
    );
  }

  /// Daftar akun baru via REST POST /auth/v1/signup
  Future<AuthSession> signUp({
    required String email,
    required String password,
  }) async {
    _ensureConfigured();
    final uri = Uri.parse('${AppConfig.normalizedBaseUrl}/auth/v1/signup');

    try {
      final response = await _client
          .post(
            uri,
            headers: _baseHeaders(),
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiErrorParser.fromResponse(response, isAuthEndpoint: true);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final accessToken = data['access_token'] as String?;
      final user = data['user'] as Map<String, dynamic>?;

      if (accessToken == null || accessToken.isEmpty || user == null) {
        throw const DataRejectedException(
          'Pendaftaran berhasil, tetapi server meminta verifikasi email terlebih dahulu. '
          'Matikan "Confirm email" di Supabase Dashboard atau cek kotak masuk email Anda.',
        );
      }

      final session = AuthSession(
        accessToken: accessToken,
        refreshToken: (data['refresh_token'] as String?) ?? '',
        userId: user['id'] as String,
        email: (user['email'] as String?) ?? email.trim(),
      );

      await _saveSession(session);
      return session;
    } catch (e) {
      throw ApiErrorParser.fromException(e);
    }
  }

  /// Masuk via REST POST /auth/v1/token?grant_type=password
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    _ensureConfigured();
    final uri = Uri.parse(
      '${AppConfig.normalizedBaseUrl}/auth/v1/token?grant_type=password',
    );

    try {
      final response = await _client
          .post(
            uri,
            headers: _baseHeaders(),
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiErrorParser.fromResponse(response, isAuthEndpoint: true);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final accessToken = data['access_token'] as String?;
      final user = data['user'] as Map<String, dynamic>?;

      if (accessToken == null || user == null) {
        throw const ServerFailureException(
          message: 'Respons login tidak menyertakan token sesi.',
        );
      }

      final session = AuthSession(
        accessToken: accessToken,
        refreshToken: (data['refresh_token'] as String?) ?? '',
        userId: user['id'] as String,
        email: (user['email'] as String?) ?? email.trim(),
      );

      await _saveSession(session);
      return session;
    } catch (e) {
      throw ApiErrorParser.fromException(e);
    }
  }

  /// Keluar via REST POST /auth/v1/logout (token lokal tetap dihapus meski sedang offline)
  Future<void> signOut() async {
    final current = await loadSavedSession();
    try {
      if (current != null && AppConfig.isConfigured) {
        final uri = Uri.parse('${AppConfig.normalizedBaseUrl}/auth/v1/logout');
        await _client
            .post(uri, headers: _baseHeaders(bearerToken: current.accessToken))
            .timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Tetap lanjut hapus token lokal walau jaringan mati
    } finally {
      await clearLocalSession();
    }
  }
}