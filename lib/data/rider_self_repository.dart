import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/landmark.dart';

/// The bits of `GET /riders/me` the rider's own screens need beyond
/// `Rider` (live-location switch, landmark permission).
class RiderSelf {
  const RiderSelf({
    required this.id,
    required this.isAvailable,
    required this.liveLocationOn,
    required this.canAddLandmarks,
    this.canShowPaymentQr = true,
  });

  factory RiderSelf.fromJson(Map<String, dynamic> json) => RiderSelf(
    id: json['id'] as String,
    isAvailable: json['isAvailable'] as bool? ?? false,
    liveLocationOn: json['liveLocationOn'] as bool? ?? false,
    canAddLandmarks: json['canAddLandmarks'] as bool? ?? false,
    canShowPaymentQr: json['canShowPaymentQr'] as bool? ?? true,
  );

  final String id;
  final bool isAvailable;
  final bool liveLocationOn;
  final bool canAddLandmarks;

  /// Admin lets this rider show the payment QR (default on).
  final bool canShowPaymentQr;
}

/// One stop on an assignment slip (`GET /assignment-slips`).
class SlipItem {
  const SlipItem({
    required this.orderId,
    required this.trackingNumber,
    required this.leg,
    required this.status,
    required this.deliveryType,
    this.scheduledPickupDate,
    this.timeWindow,
    this.contactName,
    this.contactPhone,
    this.shopName,
    required this.addressLine,
    this.landmark,
    this.placePath,
    this.warehouse,
    this.packages,
    this.remarks,
    required this.payer,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.deliveryCharge,
    required this.collectDeliveryCharge,
    required this.collectCod,
    required this.collectTotal,
    required this.currency,
  });

  factory SlipItem.fromJson(Map<String, dynamic> json) => SlipItem(
    orderId: json['orderId'] as String,
    trackingNumber: json['trackingNumber'] as String,
    leg: json['leg'] as String? ?? 'PICKUP',
    status: json['status'] as String? ?? '',
    deliveryType: json['deliveryType'] as String? ?? 'NORMAL',
    scheduledPickupDate: json['scheduledPickupDate'] as String?,
    timeWindow: json['timeWindow'] as String?,
    contactName: json['contactName'] as String?,
    contactPhone: json['contactPhone'] as String?,
    shopName: json['shopName'] as String?,
    addressLine: json['addressLine'] as String? ?? '',
    landmark: json['landmark'] as String?,
    placePath: json['placePath'] as String?,
    warehouse: json['warehouse'] as String?,
    packages: json['packages'] as String?,
    remarks: json['remarks'] as String?,
    payer: json['payer'] as String? ?? 'SENDER',
    paymentMethod: json['paymentMethod'] as String? ?? 'COD',
    paymentStatus: json['paymentStatus'] as String? ?? 'PENDING',
    deliveryCharge: _num(json['deliveryCharge']),
    collectDeliveryCharge: _num(json['collectDeliveryCharge']),
    collectCod: _num(json['collectCod']),
    collectTotal: _num(json['collectTotal']),
    currency: json['currency'] as String? ?? 'NPR',
  );

  final String orderId;
  final String trackingNumber;
  final String leg;
  final String status;
  final String deliveryType;
  final String? scheduledPickupDate;
  final String? timeWindow;
  final String? contactName;
  final String? contactPhone;
  final String? shopName;
  final String addressLine;
  final String? landmark;
  final String? placePath;
  final String? warehouse;
  final String? packages;
  final String? remarks;
  final String payer;
  final String paymentMethod;
  final String paymentStatus;
  final double deliveryCharge;
  final double collectDeliveryCharge;
  final double collectCod;
  final double collectTotal;
  final String currency;
}

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

class RiderSlip {
  const RiderSlip({
    required this.riderName,
    required this.pickups,
    required this.deliveries,
    required this.collectDeliveryCharge,
    required this.collectCod,
    required this.collectTotal,
    required this.items,
  });

  factory RiderSlip.fromJson(Map<String, dynamic> json) {
    final rider = json['rider'] as Map<String, dynamic>? ?? const {};
    final totals = json['totals'] as Map<String, dynamic>? ?? const {};
    return RiderSlip(
      riderName: rider['name'] as String? ?? '',
      pickups: (json['pickups'] as num?)?.toInt() ?? 0,
      deliveries: (json['deliveries'] as num?)?.toInt() ?? 0,
      collectDeliveryCharge: _num(totals['collectDeliveryCharge']),
      collectCod: _num(totals['collectCod']),
      collectTotal: _num(totals['collectTotal']),
      items: ((json['items'] as List?) ?? const [])
          .map((e) => SlipItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final String riderName;
  final int pickups;
  final int deliveries;
  final double collectDeliveryCharge;
  final double collectCod;
  final double collectTotal;
  final List<SlipItem> items;
}

String slipDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final riderSelfRepositoryProvider = Provider<RiderSelfRepository>((ref) {
  return RiderSelfRepository(ref.watch(dioProvider));
});

/// `GET /riders/me` flags for the signed-in rider.
final riderSelfProvider = FutureProvider.autoDispose<RiderSelf>((ref) {
  return ref.watch(riderSelfRepositoryProvider).me();
});

final myLandmarkSuggestionsProvider =
    FutureProvider.autoDispose<List<LandmarkSuggestion>>((ref) {
      return ref.watch(riderSelfRepositoryProvider).myLandmarks();
    });

/// Rider-self calls: shift-wide live location, landmark suggestions and the
/// assignment slip.
class RiderSelfRepository {
  RiderSelfRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<RiderSelf> me() => _run(() async {
    final r = await _dio.get('/riders/me');
    return RiderSelf.fromJson(r.data as Map<String, dynamic>);
  });

  Future<RiderSelf> setLiveLocation(bool on) => _run(() async {
    final r = await _dio.post('/riders/me/live-location', data: {'on': on});
    return RiderSelf.fromJson(r.data as Map<String, dynamic>);
  });

  /// Shift-wide ping (no order id).
  Future<void> ping({
    required double latitude,
    required double longitude,
    double? accuracyMeters,
    double? speedKmh,
    double? heading,
  }) => _run(() async {
    await _dio.post('/riders/me/location', data: {
      'latitude': latitude,
      'longitude': longitude,
      'accuracyMeters': ?accuracyMeters,
      'speedKmh': ?speedKmh,
      'heading': ?heading,
    });
  });

  Future<void> suggestLandmark({
    required String name,
    String? type,
    String? customType,
    required double latitude,
    required double longitude,
    String? placeNodeId,
    String? notes,
  }) => _run(() async {
    await _dio.post('/places/landmarks/rider', data: {
      'name': name,
      'type': ?type,
      if (customType != null && customType.trim().isNotEmpty) 'customType': customType.trim(),
      'latitude': latitude,
      'longitude': longitude,
      'placeNodeId': ?placeNodeId,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    });
  });

  Future<List<LandmarkSuggestion>> myLandmarks() => _run(() async {
    final r = await _dio.get('/places/landmarks/mine');
    final data = r.data;
    final list = data is List ? data : (data as Map<String, dynamic>)['data'] as List;
    return list
        .map((e) => LandmarkSuggestion.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  Map<String, dynamic> _slipQuery(DateTime from, DateTime to, bool includeCompleted) => {
    'from': slipDate(from),
    'to': slipDate(to),
    'includeCompleted': includeCompleted,
  };

  /// The rider's own slip (the server scopes riders to themselves).
  Future<List<RiderSlip>> slips({
    required DateTime from,
    required DateTime to,
    bool includeCompleted = true,
  }) => _run(() async {
    final r = await _dio.get(
      '/assignment-slips',
      queryParameters: _slipQuery(from, to, includeCompleted),
    );
    final json = r.data as Map<String, dynamic>;
    return ((json['slips'] as List?) ?? const [])
        .map((e) => RiderSlip.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  Future<Uint8List> slipsPdf({
    required DateTime from,
    required DateTime to,
    bool includeCompleted = true,
  }) => _run(() async {
    final r = await _dio.get<List<int>>(
      '/assignment-slips/pdf',
      queryParameters: _slipQuery(from, to, includeCompleted),
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(r.data!);
  });
}
