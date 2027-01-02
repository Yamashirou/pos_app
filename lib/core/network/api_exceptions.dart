import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Kategori error resmi untuk membedakan penyebab kegagalan jaringan/server
enum ApiErrorKind {
  noNetwork,
  sessionExpired,
  dataRejected,
  serverError,
}

sealed class ApiException implements Exception {
  final String title;
  final String message;
  final ApiErrorKind kind;
  final int? statusCode;

  const ApiException({
    required this.title,
    required this.message,
    required this.kind,
    this.statusCode,
  });

  @override
  String toString() => message;
}

/// 1. Tidak ada koneksi internet, mode pesawat, DNS gagal, atau server mati/timeout
class NoNetworkException extends ApiException {
  const NoNetworkException([
    String message =
        'Tidak ada koneksi internet atau server tidak dapat dijangkau. '
        'Pastikan jaringan aktif lalu coba lagi.',
  ]) : super(
          title: 'Tidak Ada Jaringan',
          message: message,
          kind: ApiErrorKind.noNetwork,
        );
}

/// 2. Token hilang, rusak, atau sesi login sudah kedaluwarsa (HTTP 401 / JWT invalid)
class SessionExpiredException extends ApiException {
  const SessionExpiredException([
    String message =
        'Sesi masuk Anda telah berakhir atau token tidak valid. '
        'Silakan masuk ulang untuk melanjutkan sinkronisasi.',
  ]) : super(
          title: 'Sesi Berakhir',
          message: message,
          kind: ApiErrorKind.sessionExpired,
          statusCode: 401,
        );
}

/// 3. Permintaan sampai ke server tetapi ditolak (validasi, email/sandi salah, RLS, duplikat)
class DataRejectedException extends ApiException {
  const DataRejectedException(
    String message, {
    super.statusCode,
  }) : super(
          title: 'Data Ditolak Server',
          message: message,
          kind: ApiErrorKind.dataRejected,
        );
}

/// 4. Gangguan internal di sisi server (HTTP 5xx)
class ServerFailureException extends ApiException {
  const ServerFailureException({
    required super.message,
    super.statusCode,
  }) : super(
          title: 'Gangguan Server',
          kind: ApiErrorKind.serverError,
        );
}

/// Helper untuk mengubah error HTTP / Socket menjadi ApiException yang spesifik
class ApiErrorParser {
  static ApiException fromException(Object error) {
    if (error is ApiException) return error;

    if (error is SocketException ||
        error is TimeoutException ||
        error is HandshakeException ||
        error is http.ClientException) {
      return const NoNetworkException();
    }

    if (error is FormatException) {
      return const ServerFailureException(
        message: 'Respons server tidak valid (bukan format JSON yang dikenali).',
      );
    }

    return const NoNetworkException(
      'Gagal menghubungi server. Periksa alamat server atau koneksi internet Anda.',
    );
  }

  static ApiException fromResponse(http.Response response, {bool isAuthEndpoint = false}) {
    final code = response.statusCode;
    final detail = _extractServerMessage(response.body);
    final lowerDetail = detail.toLowerCase();

    // Deteksi sesi berakhir / token rusak (401 atau error JWT dari PostgREST)
    final isJwtError = lowerDetail.contains('jwt') ||
        lowerDetail.contains('token') && lowerDetail.contains('invalid') ||
        lowerDetail.contains('expired');

    if (code == 401 || (!isAuthEndpoint && isJwtError)) {
      return const SessionExpiredException();
    }

    // Data ditolak server (400, 403, 404, 409, 422)
    if (code >= 400 && code < 500) {
      final friendlyMessage = _translateCommonRejection(detail, code);
      return DataRejectedException(friendlyMessage, statusCode: code);
    }

    // Gangguan server (5xx)
    return ServerFailureException(
      message: 'Server sedang bermasalah (kode $code). Silakan coba beberapa saat lagi.',
      statusCode: code,
    );
  }

  static String _extractServerMessage(String body) {
    if (body.trim().isEmpty) return '';
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final candidates = [
          decoded['msg'],
          decoded['error_description'],
          decoded['message'],
          decoded['details'],
          decoded['error'],
        ];
        for (final c in candidates) {
          if (c is String && c.trim().isNotEmpty) return c.trim();
        }
      }
    } catch (_) {
      // Abaikan jika body bukan JSON
    }
    return '';
  }

  static String _translateCommonRejection(String raw, int statusCode) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Email atau kata sandi salah.';
    }
    if (lower.contains('user already registered')) {
      return 'Email ini sudah terdaftar. Silakan masuk menggunakan akun tersebut.';
    }
    if (lower.contains('password should be at least')) {
      return 'Kata sandi terlalu pendek (minimal 6 karakter).';
    }
    if (lower.contains('row-level security')) {
      return 'Akses data ditolak oleh aturan keamanan server (RLS).';
    }
    if (raw.isNotEmpty) {
      return 'Data ditolak server ($statusCode): $raw';
    }
    return 'Permintaan ditolak oleh server (kode $statusCode).';
  }
}