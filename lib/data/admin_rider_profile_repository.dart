import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/admin_rider_profile.dart';
import '../models/pagination.dart';

final adminRiderProfileRepositoryProvider = Provider<AdminRiderProfileRepository>((ref) {
  return AdminRiderProfileRepository(ref.watch(dioProvider));
});

/// Admin rider profile, ratings, cash deposits and assignment slips.
class AdminRiderProfileRepository {
  AdminRiderProfileRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<AdminRiderProfile> profile(String id) => _run(() async {
    final r = await _dio.get('/riders/$id/profile');
    return AdminRiderProfile((r.data as Map).cast<String, dynamic>());
  });

  Future<Paginated<AdminRiderRating>> ratings(String id, Map<String, dynamic> params) => _run(() async {
    final r = await _dio.get('/riders/$id/ratings', queryParameters: params);
    return Paginated.fromJson(r.data as Map<String, dynamic>, AdminRiderRating.new);
  });

  Future<void> setRatingHidden(String riderId, String ratingId, bool hidden) =>
      _run(() => _dio.post('/riders/$riderId/ratings/$ratingId/hidden', data: {'hidden': hidden}));

  Future<List<AdminCashDeposit>> cashDeposits(String id) => _run(() async {
    final r = await _dio.get('/riders/$id/cash-deposits');
    return [for (final d in r.data as List) AdminCashDeposit((d as Map).cast<String, dynamic>())];
  });

  /// Returns the new deposit's id.
  Future<String> recordCashDeposit(String id, {required double amount, String? note, DateTime? depositedAt}) => _run(() async {
    final r = await _dio.post(
      '/riders/$id/cash-deposits',
      data: {
        'amount': amount,
        if (note != null && note.isNotEmpty) 'note': note,
        if (depositedAt != null) 'depositedAt': depositedAt.toUtc().toIso8601String(),
      },
    );
    return (r.data as Map)['id'] as String;
  });

  Future<void> deleteCashDeposit(String id, String depositId) => _run(() => _dio.delete('/riders/$id/cash-deposits/$depositId'));

  // ------------------------------------------------------------ assignment slips

  Map<String, dynamic> _slipParams({
    List<String> riderIds = const [],
    required String from,
    required String to,
    String? leg,
    bool includeCompleted = false,
  }) => {if (riderIds.isNotEmpty) 'riderId': riderIds.join(','), 'from': from, 'to': to, 'leg': ?leg, 'includeCompleted': includeCompleted};

  Future<Map<String, dynamic>> slips({
    List<String> riderIds = const [],
    required String from,
    required String to,
    String? leg,
    bool includeCompleted = false,
  }) => _run(() async {
    final r = await _dio.get(
      '/assignment-slips',
      queryParameters: _slipParams(riderIds: riderIds, from: from, to: to, leg: leg, includeCompleted: includeCompleted),
    );
    return (r.data as Map).cast<String, dynamic>();
  });

  Future<Uint8List> slipsPdf({
    List<String> riderIds = const [],
    required String from,
    required String to,
    String? leg,
    bool includeCompleted = false,
  }) => _run(() async {
    final r = await _dio.get<List<int>>(
      '/assignment-slips/pdf',
      queryParameters: _slipParams(riderIds: riderIds, from: from, to: to, leg: leg, includeCompleted: includeCompleted),
      options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(seconds: 60)),
    );
    return Uint8List.fromList(r.data ?? const []);
  });
}
