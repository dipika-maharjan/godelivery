import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/landmark.dart';
import '../models/place.dart';

final placesRepositoryProvider = Provider<PlacesRepository>((ref) {
  return PlacesRepository(ref.watch(dioProvider));
});

/// Location switches + pickable list for one leg (null: global switches,
/// every place). Cached per leg for the session; refresh with
/// `ref.invalidate(publicPlacesProvider)`.
final publicPlacesProvider = FutureProvider.family<PublicPlaces, LocationLeg?>((ref, leg) async {
  try {
    return await ref.watch(placesRepositoryProvider).publicPlaces(leg: leg);
  } catch (_) {
    return PublicPlaces.fallback.withLeg(leg);
  }
});

/// Landmark types with label + emoji; cached for the session.
final landmarkTypesProvider = FutureProvider<List<LandmarkType>>((ref) async {
  try {
    return await ref.watch(placesRepositoryProvider).landmarkTypes();
  } catch (_) {
    return const [];
  }
});

/// `/places*` — list-based locations and their rates.
class PlacesRepository {
  PlacesRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<PublicPlaces> publicPlaces({LocationLeg? leg}) => _run(() async {
        final r = await _dio.get('/places/public', queryParameters: {
          if (leg != null) 'for': leg.query,
        });
        return PublicPlaces.fromJson(r.data as Map<String, dynamic>);
      });

  /// Whether a place / landmark / point may be used for [leg]
  /// (`POST /places/check`).
  Future<LocationAvailability> checkAvailability({
    required LocationLeg leg,
    String? placeNodeId,
    String? landmarkId,
    double? latitude,
    double? longitude,
  }) =>
      _run(() async {
        final r = await _dio.post('/places/check', data: {
          'leg': leg.json,
          'placeNodeId': ?placeNodeId,
          'landmarkId': ?landmarkId,
          'latitude': ?latitude,
          'longitude': ?longitude,
        });
        return LocationAvailability.fromJson(r.data as Map<String, dynamic>);
      });

  Future<PlacesAdmin> overview() => _run(() async {
        final r = await _dio.get('/places');
        return PlacesAdmin.fromJson(r.data as Map<String, dynamic>);
      });

  Future<LocationSettings> updateSettings(Map<String, dynamic> changes) => _run(() async {
        final r = await _dio.patch('/places/settings', data: changes);
        return LocationSettings.fromJson(r.data as Map<String, dynamic>);
      });

  Future<void> saveLevels(List<PlaceLevel> levels) => _run(() async {
        await _dio.put('/places/levels', data: {'levels': levels.map((l) => l.toJson()).toList()});
      });

  Future<PlaceNode> create({String? parentId, required String name, double? price}) => _run(() async {
        final r = await _dio.post('/places/nodes', data: {
          'parentId': parentId,
          'name': name,
          if (price != null) 'price': price,
        });
        return PlaceNode.fromJson(r.data as Map<String, dynamic>);
      });

  /// Each map is `{id, ...changedFields}`; `null` values clear a field.
  Future<void> patch(List<Map<String, dynamic>> updates) => _run(() async {
        await _dio.patch('/places/nodes', data: {'updates': updates});
      });

  Future<void> delete(List<String> ids) => _run(() async {
        await _dio.post('/places/nodes/delete', data: {'ids': ids});
      });

  Future<List<PlaceRoute>> routes() => _run(() async {
        final r = await _dio.get('/places/routes');
        return (r.data as List).map((e) => PlaceRoute.fromJson(e as Map<String, dynamic>)).toList();
      });

  /// price null removes the route.
  Future<List<PlaceRoute>> saveRoute({
    required String fromNodeId,
    required String toNodeId,
    double? price,
    bool bidirectional = true,
  }) =>
      _run(() async {
        final r = await _dio.put('/places/routes', data: {
          'items': [
            {'fromNodeId': fromNodeId, 'toNodeId': toNodeId, 'price': price, 'bidirectional': bidirectional},
          ],
        });
        return (r.data as List).map((e) => PlaceRoute.fromJson(e as Map<String, dynamic>)).toList();
      });

  Future<List<LandmarkType>> landmarkTypes() => _run(() async {
        final r = await _dio.get('/places/landmark-types');
        return (r.data as List).map((e) => LandmarkType.fromJson(e as Map<String, dynamic>)).toList();
      });

  /// Listed landmarks near a place node (its sub-places and parents too) or,
  /// without a node, near [lat]/[lng]. With [leg], only landmarks offered
  /// for that leg.
  Future<List<Landmark>> searchLandmarks({
    LocationLeg? leg,
    String? nodeId,
    String? q,
    String? type,
    double? lat,
    double? lng,
    int limit = 20,
  }) =>
      _run(() async {
        final r = await _dio.get('/places/landmarks/search', queryParameters: {
          if (leg != null) 'for': leg.query,
          if (nodeId != null) 'nodeId': nodeId,
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          if (type != null) 'type': type,
          if (lat != null) 'lat': lat,
          if (lng != null) 'lng': lng,
          'limit': limit,
        });
        return (r.data as List).map((e) => Landmark.fromJson(e as Map<String, dynamic>)).toList();
      });
}
