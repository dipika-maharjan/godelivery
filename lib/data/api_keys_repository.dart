import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/api_key.dart';

final apiKeysRepositoryProvider = Provider<ApiKeysRepository>((ref) {
  return ApiKeysRepository(ref.watch(dioProvider));
});

/// Partner/integration API key management: `/api-keys*`.
class ApiKeysRepository {
  ApiKeysRepository(this._dio);

  final Dio _dio;

  Future<List<ApiKeyListItem>> list() async {
    try {
      final response = await _dio.get('/api-keys');
      return (response.data as List)
          .map((e) => ApiKeyListItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<CreatedApiKey> create({required String name, List<String>? scopes}) async {
    try {
      final response = await _dio.post(
        '/api-keys',
        data: {'name': name, if (scopes != null) 'scopes': scopes},
      );
      return CreatedApiKey.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> revoke(String id) async {
    try {
      await _dio.delete('/api-keys/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Admin: partner tokens across accounts. [status]: active, revoked or expired.
  Future<List<AdminApiKey>> adminList({String? userId, String? partnerId, String? q, String? status}) async {
    try {
      final response = await _dio.get(
        '/api-keys/admin',
        queryParameters: {
          'userId': ?userId,
          'partnerId': ?partnerId,
          if (q != null && q.isNotEmpty) 'q': q,
          'status': ?status,
        },
      );
      return (response.data as List).map((e) => AdminApiKey.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Admin: create a token acting as [userId], or as the account of
  /// [partnerId]; the secret is returned once.
  Future<CreatedApiKey> adminCreate({
    String? userId,
    String? partnerId,
    required String name,
    List<String>? scopes,
    DateTime? expiresAt,
  }) async {
    try {
      final response = await _dio.post(
        '/api-keys/admin',
        data: {
          'userId': ?userId,
          'partnerId': ?partnerId,
          'name': name,
          'scopes': ?scopes,
          if (expiresAt != null) 'expiresAt': expiresAt.toUtc().toIso8601String(),
        },
      );
      return CreatedApiKey.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Admin: partner accounts, for picking who a new token is for.
  Future<List<PartnerOption>> adminPartners() async {
    try {
      final response = await _dio.get('/partner-accounts');
      return (response.data as List).map((e) => PartnerOption.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> adminRevoke(String id) async {
    try {
      await _dio.delete('/api-keys/admin/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}
