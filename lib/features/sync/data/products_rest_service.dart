import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/api_exceptions.dart';
import '../../auth/data/auth_service.dart';

class ProductsRestService {
  static const _timeout = Duration(seconds: 12);

  final http.Client _client;

  ProductsRestService({http.Client? client})
      : _client = client ?? http.Client();

  void _ensureConfigured() {
    if (!AppConfig.isConfigured) {
      throw const NoNetworkException(
        'Konfigurasi server belum diisi. Jalankan dengan '
        '--dart-define-from-file=env.json',
      );
    }
  }

  Map<String, String> _headers(AuthSession session, {String? prefer}) {
    final headers = <String, String>{
      'apikey': AppConfig.supabaseAnonKey,
      'Authorization': 'Bearer ${session.accessToken}',
      'Content-Type': 'application/json',
    };
    if (prefer != null) {
      headers['Prefer'] = prefer;
    }
    return headers;
  }

  /// 1. BACA (GET) seluruh produk milik akun ini dari server
  Future<List<ProductsCompanion>> fetchProducts(AuthSession session) async {
    _ensureConfigured();
    final uri = Uri.parse(
      '${AppConfig.normalizedBaseUrl}/rest/v1/products'
      '?select=*&user_id=eq.${Uri.encodeComponent(session.userId)}'
      '&is_deleted=eq.false&order=updated_at.desc',
    );

    try {
      final response =
          await _client.get(uri, headers: _headers(session)).timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiErrorParser.fromResponse(response);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        throw const ServerFailureException(
          message: 'Format daftar produk dari server tidak sesuai.',
        );
      }

      return decoded
          .whereType<Map<String, dynamic>>()
          .map(_fromRemoteJson)
          .toList();
    } catch (e) {
      throw ApiErrorParser.fromException(e);
    }
  }

  /// 2. TULIS (POST upsert) satu produk ke server via HTTP REST
  Future<void> upsertProduct(AuthSession session, Product product) async {
    _ensureConfigured();
    final uri = Uri.parse('${AppConfig.normalizedBaseUrl}/rest/v1/products');

    final payload = <String, dynamic>{
      'id': product.id,
      'user_id': session.userId,
      'name': product.name,
      'sku': product.sku,
      'category': product.category,
      'buy_price': product.buyPrice,
      'sell_price': product.sellPrice,
      'stock': product.stock,
      'min_stock_alert': product.minStockAlert,
      'is_deleted': product.isDeleted,
      'updated_at': product.updatedAt.toUtc().toIso8601String(),
    };

    try {
      final response = await _client
          .post(
            uri,
            headers: _headers(
              session,
              prefer: 'resolution=merge-duplicates,return=minimal',
            ),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiErrorParser.fromResponse(response);
      }
    } catch (e) {
      throw ApiErrorParser.fromException(e);
    }
  }

  /// 3. HAPUS (DELETE) produk dari server via HTTP REST
  Future<void> deleteProduct(AuthSession session, String productId) async {
    _ensureConfigured();
    final uri = Uri.parse(
      '${AppConfig.normalizedBaseUrl}/rest/v1/products'
      '?id=eq.${Uri.encodeComponent(productId)}'
      '&user_id=eq.${Uri.encodeComponent(session.userId)}',
    );

    try {
      final response = await _client
          .delete(uri, headers: _headers(session))
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiErrorParser.fromResponse(response);
      }
    } catch (e) {
      throw ApiErrorParser.fromException(e);
    }
  }

  ProductsCompanion _fromRemoteJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse((json['updated_at'] as String?) ?? '');
    return ProductsCompanion(
      id: drift.Value(json['id'] as String),
      name: drift.Value(json['name'] as String),
      sku: drift.Value(json['sku'] as String?),
      category: drift.Value((json['category'] as String?) ?? 'Sembako'),
      buyPrice: drift.Value((json['buy_price'] as num).toInt()),
      sellPrice: drift.Value((json['sell_price'] as num).toInt()),
      stock: drift.Value((json['stock'] as num).toInt()),
      minStockAlert:
          drift.Value((json['min_stock_alert'] as num?)?.toInt() ?? 5),
      isDeleted: drift.Value((json['is_deleted'] as bool?) ?? false),
      isSynced: const drift.Value(true),
      updatedAt: drift.Value(parsedDate?.toLocal() ?? DateTime.now()),
    );
  }
}
