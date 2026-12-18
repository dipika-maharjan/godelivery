import 'package:dio/dio.dart';

const _rateLimitMessage =
    'We’re receiving a high volume of requests right now. '
    'Please wait a moment and try again.';

/// A user-presentable wrapper around a failed API call.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code});

  factory ApiException.fromDioException(DioException error) {
    final data = error.response?.data;
    String? message;
    String? code;
    if (data is Map) {
      if (data['code'] is String) code = data['code'] as String;
      final rawMessage = data['message'];
      if (rawMessage is String) {
        message = rawMessage;
      } else if (rawMessage is List && rawMessage.isNotEmpty) {
        message = rawMessage.join(', ');
      }
    }
    final isRateLimited =
        error.response?.statusCode == 429 ||
        (message?.toLowerCase().contains('throttlerexception') ?? false);
    if (isRateLimited) {
      message = _rateLimitMessage;
    }
    message ??= switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'The connection timed out. Please try again.',
      DioExceptionType.connectionError =>
        "Couldn't reach the server. Check your connection and try again.",
      _ => error.message ?? 'Something went wrong. Please try again.',
    };
    return ApiException(message, statusCode: error.response?.statusCode, code: code);
  }

  final String message;
  final int? statusCode;

  /// Machine-readable error code from the body, e.g. `KYC_REQUIRED`.
  final String? code;

  @override
  String toString() => message;
}
