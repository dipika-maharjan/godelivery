import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/payment_qr.dart';

final paymentQrsRepositoryProvider = Provider<PaymentQrsRepository>((ref) {
  return PaymentQrsRepository(ref.watch(dioProvider));
});

/// Admin list of payment QR codes (`GET /payment-qrs`).
final adminPaymentQrsProvider = FutureProvider.autoDispose<List<PaymentQr>>((ref) {
  return ref.watch(paymentQrsRepositoryProvider).list();
});

/// Payment QR codes: admin CRUD (`/payment-qrs*`) and per-order QR
/// (`GET /orders/:id/payment-qr`).
class PaymentQrsRepository {
  PaymentQrsRepository(this._dio);

  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<PaymentQr>> list() => _call(() async {
    final response = await _dio.get('/payment-qrs');
    return (response.data as List).map((e) => PaymentQr.fromJson(e as Map<String, dynamic>)).toList();
  });

  Future<ParsedPaymentQr> parse(String payload) => _call(() async {
    final response = await _dio.post('/payment-qrs/parse', data: {'payload': payload});
    return ParsedPaymentQr.fromJson(response.data as Map<String, dynamic>);
  });

  /// [data] follows CreatePaymentQrDto.
  Future<PaymentQr> create(Map<String, dynamic> data) => _call(() async {
    final response = await _dio.post('/payment-qrs', data: data);
    return PaymentQr.fromJson(response.data as Map<String, dynamic>);
  });

  /// [data] follows UpdatePaymentQrDto.
  Future<PaymentQr> update(String id, Map<String, dynamic> data) => _call(() async {
    final response = await _dio.patch('/payment-qrs/$id', data: data);
    return PaymentQr.fromJson(response.data as Map<String, dynamic>);
  });

  Future<void> delete(String id) => _call(() async {
    await _dio.delete('/payment-qrs/$id');
  });

  /// [orderId] may be the id or the tracking number.
  Future<OrderPaymentQr> forOrder(String orderId, OrderPaymentQrKind kind) => _call(() async {
    final response = await _dio.get('/orders/$orderId/payment-qr', queryParameters: {'kind': kind.apiValue});
    return OrderPaymentQr.fromJson(response.data as Map<String, dynamic>);
  });
}
