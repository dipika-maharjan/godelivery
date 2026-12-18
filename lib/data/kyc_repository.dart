import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/kyc.dart';

final kycRepositoryProvider = Provider<KycRepository>((ref) {
  return KycRepository(ref.watch(dioProvider));
});

/// The signed-in customer's KYC (`GET /kyc/me`), incl. its order rule.
final myKycProvider = FutureProvider.autoDispose<Kyc>((ref) {
  return ref.watch(kycRepositoryProvider).getMine();
});

/// Admin KYC detail for one user.
final adminKycProvider = FutureProvider.autoDispose.family<Kyc, String>((ref, userId) {
  return ref.watch(kycRepositoryProvider).getForUser(userId);
});

final kycSettingsProvider = FutureProvider.autoDispose<KycSettings>((ref) {
  return ref.watch(kycRepositoryProvider).getSettings();
});

/// Customer/rider KYC + admin review: `/kyc*`.
class KycRepository {
  KycRepository(this._dio);

  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Map<String, dynamic> _map(Response<dynamic> r) => r.data as Map<String, dynamic>;

  Future<Kyc> getMine() => _call(() async => Kyc.fromJson(_map(await _dio.get('/kyc/me'))));

  /// [body] follows UpdateMyKycDto; include `submit: true` to send for review.
  Future<Kyc> updateMine(Map<String, dynamic> body) =>
      _call(() async => Kyc.fromJson(_map(await _dio.put('/kyc/me', data: body))));

  Future<KycPage> list({
    String? status,
    String? q,
    String? taxIdType,
    String? role,
    String? orderMode,
    String? sortBy,
    String? sortDir,
    int page = 1,
    int pageSize = 30,
  }) => _call(() async {
    final r = await _dio.get(
      '/kyc',
      queryParameters: {
        'status': ?status,
        if (q != null && q.isNotEmpty) 'q': q,
        'taxIdType': ?taxIdType,
        'role': ?role,
        'orderMode': ?orderMode,
        'sortBy': ?sortBy,
        'sortDir': ?sortDir,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return KycPage.fromJson(_map(r));
  });

  Future<Kyc> getForUser(String userId) => _call(() async => Kyc.fromJson(_map(await _dio.get('/kyc/users/$userId'))));

  /// [body] follows AdminUpdateKycDto.
  Future<Kyc> updateForUser(String userId, Map<String, dynamic> body) =>
      _call(() async => Kyc.fromJson(_map(await _dio.put('/kyc/users/$userId', data: body))));

  Future<void> verify(String userId) => _call(() async {
    await _dio.post('/kyc/users/$userId/verify');
  });

  Future<void> reject(String userId, String reason) => _call(() async {
    await _dio.post('/kyc/users/$userId/reject', data: {'reason': reason});
  });

  /// [action]: VERIFY | REJECT | RESET. Returns `{updated, failed}`.
  Future<Map<String, dynamic>> bulkStatus(List<String> userIds, String action, {String? reason}) => _call(() async {
    final r = await _dio.post(
      '/kyc/bulk-status',
      data: {'userIds': userIds, 'action': action, if (reason != null && reason.isNotEmpty) 'reason': reason},
    );
    return _map(r);
  });

  /// [mode] null = follow the global rule.
  Future<void> setOrderRule(String userId, {String? mode, int? limit, String? period}) => _call(() async {
    await _dio.patch('/kyc/users/$userId/order-rule', data: {'mode': mode, 'limit': ?limit, 'period': ?period});
  });

  Future<Map<String, dynamic>> bulkOrderRule(List<String> userIds, {String? mode, int? limit, String? period}) =>
      _call(() async {
        final r = await _dio.post(
          '/kyc/order-rule/bulk',
          data: {'userIds': userIds, 'mode': mode, 'limit': ?limit, 'period': ?period},
        );
        return _map(r);
      });

  Future<KycSettings> getSettings() => _call(() async => KycSettings.fromJson(_map(await _dio.get('/kyc/settings'))));

  Future<void> updateSettings({String? orderMode, int? orderLimit, String? limitPeriod, String? blockMessage}) =>
      _call(() async {
        await _dio.patch(
          '/kyc/settings',
          data: {
            'orderMode': ?orderMode,
            'orderLimit': ?orderLimit,
            'limitPeriod': ?limitPeriod,
            'blockMessage': blockMessage,
          },
        );
      });
}
