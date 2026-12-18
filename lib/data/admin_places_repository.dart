import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/admin_places.dart';
import '../models/pagination.dart';

final adminPlacesRepositoryProvider = Provider<AdminPlacesRepository>((ref) {
  return AdminPlacesRepository(ref.watch(dioProvider));
});

final adminLandmarkTypesProvider = FutureProvider<List<AdminLandmarkType>>((ref) {
  return ref.watch(adminPlacesRepositoryProvider).landmarkTypes();
});

final adminRateCentersProvider = FutureProvider.autoDispose<List<AdminRateCenter>>((ref) {
  return ref.watch(adminPlacesRepositoryProvider).centers();
});

/// nodeId -> rateCenterId, read from the raw admin overview.
final adminNodeCentersProvider = FutureProvider.autoDispose<Map<String, String?>>((ref) {
  return ref.watch(adminPlacesRepositoryProvider).nodeCenters();
});

/// Admin landmarks, rate centres and list import/export (`/places/*`).
class AdminPlacesRepository {
  AdminPlacesRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Map<String, dynamic> _map(Object? v) => (v as Map).cast<String, dynamic>();

  Future<List<AdminLandmarkType>> landmarkTypes() => _run(() async {
    final r = await _dio.get('/places/landmark-types');
    return [for (final t in r.data as List) AdminLandmarkType(_map(t))];
  });

  Future<Map<String, String?>> nodeCenters() => _run(() async {
    final r = await _dio.get('/places');
    final nodes = (r.data as Map)['nodes'] as List? ?? const [];
    return {for (final n in nodes) (n as Map)['id'] as String: n['rateCenterId'] as String?};
  });

  // ------------------------------------------------------------ landmarks

  /// `{data, meta, statusCounts}`.
  Future<(Paginated<AdminLandmark>, Map<String, int>)> landmarks(Map<String, dynamic> params) => _run(() async {
    final r = await _dio.get('/places/landmarks', queryParameters: params);
    final json = _map(r.data);
    final counts = (json['statusCounts'] as Map? ?? const {}).map((k, v) => MapEntry('$k', (v as num).toInt()));
    return (Paginated.fromJson(json, AdminLandmark.new), counts);
  });

  Future<List<AdminLandmarkSuggestion>> orderSuggestions({String? nodeId}) => _run(() async {
    final r = await _dio.get('/places/landmarks/order-suggestions', queryParameters: {'nodeId': ?nodeId});
    return [for (final s in r.data as List) AdminLandmarkSuggestion(_map(s))];
  });

  /// Returns the new landmark's id.
  Future<String> createLandmark(Map<String, dynamic> body) => _run(() async {
    final r = await _dio.post('/places/landmarks', data: body);
    return (r.data as Map)['id'] as String;
  });

  /// Every landmark (any status) under [nodeId] incl. sub-places — for
  /// delete snapshots.
  Future<List<AdminLandmark>> allLandmarksUnder(String nodeId) async {
    final out = <AdminLandmark>[];
    var page = 1;
    while (true) {
      final (p, _) = await landmarks({'nodeId': nodeId, 'includeChildren': true, 'page': page, 'pageSize': 100});
      out.addAll(p.data);
      if (page >= p.meta.totalPages) break;
      page++;
    }
    return out;
  }

  Future<void> updateLandmark(String id, Map<String, dynamic> body) => _run(() => _dio.patch('/places/landmarks/$id', data: body));

  Future<void> approveLandmark(String id, [Map<String, dynamic> edits = const {}]) =>
      _run(() => _dio.post('/places/landmarks/$id/approve', data: edits));

  Future<void> rejectLandmark(String id, {String? reason}) =>
      _run(() => _dio.post('/places/landmarks/$id/reject', data: {if (reason != null && reason.isNotEmpty) 'reason': reason}));

  Future<void> deleteLandmarks(List<String> ids) => _run(() => _dio.post('/places/landmarks/delete', data: {'ids': ids}));

  // ------------------------------------------------------------ rate centres

  Future<List<AdminRateCenter>> centers() => _run(() async {
    final r = await _dio.get('/places/centers');
    return [for (final c in r.data as List) AdminRateCenter(_map(c))];
  });

  Future<AdminRateCenter> saveCenter(String? id, Map<String, dynamic> body) => _run(() async {
    final r = id == null ? await _dio.post('/places/centers', data: body) : await _dio.patch('/places/centers/$id', data: body);
    return AdminRateCenter(_map(r.data));
  });

  Future<void> deleteCenter(String id) => _run(() => _dio.delete('/places/centers/$id'));

  Future<AdminApplyRatesResult> applyRates(
    String id, {
    List<String>? nodeIds,
    bool onlyEmpty = false,
    bool assign = false,
    bool dryRun = true,
  }) => _run(() async {
    final r = await _dio.post(
      '/places/centers/$id/apply-rates',
      data: {'nodeIds': ?nodeIds, 'onlyEmpty': onlyEmpty, 'assign': assign, 'dryRun': dryRun},
    );
    return AdminApplyRatesResult(_map(r.data));
  });

  /// Sets the rate centre of place nodes (null clears).
  Future<void> setNodeCenter(List<String> nodeIds, String? centerId) => _run(
    () => _dio.patch(
      '/places/nodes',
      data: {
        'updates': [
          for (final id in nodeIds) {'id': id, 'rateCenterId': centerId},
        ],
      },
    ),
  );

  // ------------------------------------------------------------ import / export

  Future<Uint8List> _bytes(String path, [Map<String, dynamic>? params]) => _run(() async {
    final r = await _dio.get<List<int>>(
      path,
      queryParameters: params,
      options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(seconds: 60)),
    );
    return Uint8List.fromList(r.data ?? const []);
  });

  /// [format] csv|xlsx|pdf, [sheet] places|landmarks|centers.
  Future<Uint8List> export({required String format, String sheet = 'places'}) =>
      _bytes('/places/export', {'format': format, 'sheet': sheet});

  Future<Uint8List> importTemplate() => _bytes('/places/import-template');

  Future<AdminPlacesImportResult> import({required String filename, List<int>? bytes, String? path}) => _run(() async {
    final file = bytes != null
        ? MultipartFile.fromBytes(bytes, filename: filename)
        : await MultipartFile.fromFile(path!, filename: filename);
    final r = await _dio.post(
      '/places/import',
      data: FormData.fromMap({'file': file}),
      options: Options(contentType: 'multipart/form-data', receiveTimeout: const Duration(seconds: 120)),
    );
    return AdminPlacesImportResult(_map(r.data));
  });
}
