import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/pagination.dart';

final adminListsRepositoryProvider = Provider<AdminListsRepository>((ref) {
  return AdminListsRepository(ref.watch(dioProvider));
});

/// Generic admin list reads (`{data, meta}` endpoints with filter/sort
/// params) plus a few admin order calls the shared order repository lacks.
class AdminListsRepository {
  AdminListsRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// GET [path] with [params]; rows parsed by [parse].
  Future<Paginated<T>> list<T>(String path, Map<String, dynamic> params, T Function(Map<String, dynamic>) parse) => _run(() async {
    final r = await _dio.get(path, queryParameters: params);
    return Paginated.fromJson(r.data as Map<String, dynamic>, parse);
  });

  /// Rows as raw JSON maps.
  Future<Paginated<Map<String, dynamic>>> raw(String path, Map<String, dynamic> params) => list(path, params, (j) => j);

  Future<void> updateFeedback(String id, String status) => _run(() => _dio.patch('/feedback/$id', data: {'status': status}));

  // ------------------------------------------------------------ orders

  /// Raw order JSON (payment proofs, rider ratings).
  Future<Map<String, dynamic>> orderJson(String id) => _run(() async {
    final r = await _dio.get('/orders/$id');
    return (r.data as Map).cast<String, dynamic>();
  });

  Future<String> proofDownloadUrl(String orderId, String proofId) => _run(() async {
    final r = await _dio.get('/orders/$orderId/payment-proofs/$proofId/download-url');
    return (r.data as Map)['url'] as String;
  });

  Future<void> approveProof(String orderId, String proofId) => _run(() => _dio.post('/orders/$orderId/payment-proofs/$proofId/approve'));

  Future<void> rejectProof(String orderId, String proofId, String reason) =>
      _run(() => _dio.post('/orders/$orderId/payment-proofs/$proofId/reject', data: {'reason': reason}));
}
