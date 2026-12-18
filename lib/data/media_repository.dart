import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';

class UploadTicket {
  const UploadTicket({required this.assetId, required this.uploadUrl});

  factory UploadTicket.fromJson(Map<String, dynamic> json) {
    return UploadTicket(
      assetId: json['assetId'] as String,
      uploadUrl: json['uploadUrl'] as String,
    );
  }

  final String assetId;
  final String uploadUrl;
}

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return MediaRepository(ref.watch(dioProvider));
});

/// Presigned view URL for a media asset, cached per [assetId] so repeat
/// widget rebuilds don't re-request it (it's valid for a short TTL only).
final mediaDownloadUrlProvider = FutureProvider.family<String, String>((
  ref,
  assetId,
) {
  return ref.watch(mediaRepositoryProvider).getDownloadUrl(assetId);
});

class MediaRepository {
  MediaRepository(this._dio);

  final Dio _dio;

  Future<UploadTicket> requestUploadUrl({
    required String purpose,
    required String filename,
    required String mimeType,
    required int sizeBytes,
  }) async {
    try {
      final response = await _dio.post(
        '/media/uploads',
        data: {
          'purpose': purpose,
          'filename': filename,
          'mimeType': mimeType,
          'sizeBytes': sizeBytes,
        },
      );
      // log

      return UploadTicket.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<String> getDownloadUrl(String assetId) async {
    try {
      final response = await _dio.get('/media/$assetId/download-url');
      return (response.data as Map<String, dynamic>)['url'] as String;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Uploads directly to the presigned MinIO URL — deliberately not using
  /// [dioProvider]'s client, which injects the API baseUrl/auth header that
  /// would break this absolute, unauthenticated URL.
  Future<void> uploadBytes({
    required String uploadUrl,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    try {
      await Dio().put(
        uploadUrl,
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {
            'Content-Type': mimeType,
            Headers.contentLengthHeader: bytes.length,
          },
        ),
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Requests a presigned URL for [purpose], uploads [bytes] to it and
  /// returns the new asset id.
  Future<String> uploadImage({
    required String purpose,
    required String filename,
    required Uint8List bytes,
    String? mimeType,
  }) async {
    final type = mimeType ?? imageMimeTypeFor(filename);
    final ticket = await requestUploadUrl(
      purpose: purpose,
      filename: filename,
      mimeType: type,
      sizeBytes: bytes.length,
    );
    await uploadBytes(uploadUrl: ticket.uploadUrl, bytes: bytes, mimeType: type);
    return ticket.assetId;
  }
}

/// jpeg/png/webp from a file name; jpeg when unknown.
String imageMimeTypeFor(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}
