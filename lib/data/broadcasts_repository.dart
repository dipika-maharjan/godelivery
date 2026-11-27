import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/broadcast.dart';
import '../models/pagination.dart';

final broadcastsRepositoryProvider = Provider<BroadcastsRepository>((ref) {
  return BroadcastsRepository(ref.watch(dioProvider));
});

/// Admin custom push / bulk SMS: `/broadcasts*`.
class BroadcastsRepository {
  BroadcastsRepository(this._dio);

  final Dio _dio;

  Future<Paginated<Broadcast>> list({int page = 1, int pageSize = 30}) async {
    try {
      final response = await _dio.get(
        '/broadcasts',
        queryParameters: {'page': page, 'pageSize': pageSize},
      );
      return Paginated.fromJson(
        response.data as Map<String, dynamic>,
        Broadcast.fromJson,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<BroadcastPreview> preview(BroadcastAudience audience) async {
    try {
      final response = await _dio.get(
        '/broadcasts/preview',
        queryParameters: {'audience': audience.json},
      );
      return BroadcastPreview.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> send({
    required String title,
    required String body,
    required BroadcastAudience audience,
    required bool sendPush,
    required bool sendSms,
    String? smsText,
    String? link,
    List<String> userIds = const [],
    List<String> extraPhones = const [],
  }) async {
    try {
      await _dio.post(
        '/broadcasts',
        data: {
          'title': title,
          'body': body,
          'audience': audience.json,
          'sendPush': sendPush,
          'sendSms': sendSms,
          if (smsText != null && smsText.isNotEmpty) 'smsText': smsText,
          if (link != null && link.isNotEmpty) 'link': link,
          if (audience == BroadcastAudience.specificUsers) 'userIds': userIds,
          if (audience == BroadcastAudience.specificUsers && extraPhones.isNotEmpty)
            'extraPhones': extraPhones,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> delete(String id) async {
    try {
      await _dio.delete('/broadcasts/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}
