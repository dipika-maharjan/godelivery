import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/campaign.dart';

export '../models/campaign.dart' show CampaignJoinResult;

final campaignsRepositoryProvider = Provider<CampaignsRepository>((ref) {
  return CampaignsRepository(ref.watch(dioProvider));
});

final publicOffersProvider = FutureProvider.autoDispose<List<PublicOffer>>((
  ref,
) {
  return ref.watch(campaignsRepositoryProvider).listPublic();
});

final publicOfferProvider = FutureProvider.autoDispose
    .family<PublicOffer, String>((ref, slugOrCode) {
      return ref.watch(campaignsRepositoryProvider).getPublic(slugOrCode);
    });

/// A public offer (`CampaignResponseDto`), the fields the app shows.
class PublicOffer {
  const PublicOffer({
    required this.slug,
    required this.code,
    required this.requiresCode,
    required this.name,
    this.headline,
    this.description,
    required this.audience,
    required this.rewardType,
    this.rewardValue,
    this.maxDiscount,
    this.ordersPerUser,
    this.maxParticipants,
    this.spotsLeft,
    this.endsAt,
    this.maxWeightKg,
    this.zoneName,
    required this.state,
  });

  factory PublicOffer.fromJson(Map<String, dynamic> json) => PublicOffer(
    slug: json['slug'] as String,
    code: json['code'] as String,
    requiresCode: json['requiresCode'] != false,
    name: json['name'] as String,
    headline: json['headline'] as String?,
    description: json['description'] as String?,
    audience: json['audience'] as String? ?? 'NEW_USERS',
    rewardType: json['rewardType'] as String? ?? 'FREE_DELIVERY',
    rewardValue: num.tryParse('${json['rewardValue'] ?? ''}'),
    maxDiscount: num.tryParse('${json['maxDiscount'] ?? ''}'),
    ordersPerUser: json['ordersPerUser'] as int?,
    maxParticipants: json['maxParticipants'] as int?,
    spotsLeft: json['spotsLeft'] as int?,
    endsAt: json['endsAt'] == null
        ? null
        : DateTime.tryParse(json['endsAt'] as String),
    maxWeightKg: (json['maxWeightKg'] as num?)?.toDouble(),
    zoneName: (json['zone'] as Map<String, dynamic>?)?['name'] as String?,
    state: json['state'] as String? ?? 'OPEN',
  );

  final String slug;
  final String code;
  final bool requiresCode;
  final String name;
  final String? headline;
  final String? description;
  final String audience;
  final String rewardType;
  final num? rewardValue;
  final num? maxDiscount;
  final int? ordersPerUser;
  final int? maxParticipants;
  final int? spotsLeft;
  final DateTime? endsAt;
  final double? maxWeightKg;
  final String? zoneName;

  /// OPEN, SCHEDULED, ENDED, FULL or INACTIVE.
  final String state;

  bool get isOpen => state == 'OPEN';
  bool get newUsersOnly => audience == 'NEW_USERS';

  String get title => (headline?.isNotEmpty ?? false) ? headline! : name;

  /// Same wording as the website: "Free delivery", "25% off delivery"…
  String get reward {
    String rs(num v) => 'Rs ${v % 1 == 0 ? v.toInt() : v}';
    final cap = maxDiscount != null
        ? ' (up to ${rs(maxDiscount!)} per order)'
        : '';
    return switch (rewardType) {
      'PERCENT_OFF' => '${rewardValue ?? 0}% off delivery$cap',
      'FLAT_OFF' => '${rs(rewardValue ?? 0)} off delivery$cap',
      'FIXED_RATE' => '${rs(rewardValue ?? 0)} fixed-rate delivery',
      _ => 'Free delivery$cap',
    };
  }

  String get orders => ordersPerUser == null
      ? 'every order'
      : ordersPerUser == 1
      ? 'your first order'
      : 'your first $ordersPerUser orders';
}

class CampaignsRepository {
  CampaignsRepository(this._dio);

  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<PublicOffer>> listPublic() => _call(() async {
    final response = await _dio.get('/campaigns/public');
    return (response.data as List)
        .map((e) => PublicOffer.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  Future<PublicOffer> getPublic(String slugOrCode) => _call(() async {
    final response = await _dio.get(
      '/campaigns/public/${Uri.encodeComponent(slugOrCode)}',
    );
    return PublicOffer.fromJson(response.data as Map<String, dynamic>);
  });

  /// Signed-in customer: apply a code to the current account.
  Future<CampaignJoinResult> join(String code) => _call(() async {
    final response = await _dio.post('/campaigns/join', data: {'code': code});
    return CampaignJoinResult.fromJson(response.data as Map<String, dynamic>);
  });
}
