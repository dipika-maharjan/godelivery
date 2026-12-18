/// Customer KYC (business verification). Matches `KycDto` and friends.
library;

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

const kycStatuses = ['NOT_SUBMITTED', 'PENDING', 'VERIFIED', 'REJECTED'];
const kycOrderModes = ['OFF', 'REQUIRE_VERIFIED', 'LIMIT_UNVERIFIED'];
const kycLimitPeriods = ['TOTAL', 'DAY', 'WEEK', 'MONTH'];

String kycStatusLabel(String status) => switch (status) {
  'NOT_SUBMITTED' => 'Not submitted',
  'PENDING' => 'Pending review',
  'VERIFIED' => 'Verified',
  'REJECTED' => 'Rejected',
  _ => status,
};

String kycOrderModeLabel(String? mode) => switch (mode) {
  null => 'Follow global rule',
  'OFF' => 'No restriction',
  'REQUIRE_VERIFIED' => 'Verified only',
  'LIMIT_UNVERIFIED' => 'Limit unverified',
  _ => mode,
};

String kycPeriodLabel(String period) => switch (period) {
  'TOTAL' => 'in total',
  'DAY' => 'per day',
  'WEEK' => 'per week',
  'MONTH' => 'per month',
  _ => period,
};

/// Rider KYC document kinds (`KycDocumentKind`), in display order.
const kycDocumentKinds = [
  'CITIZENSHIP_FRONT',
  'CITIZENSHIP_BACK',
  'LICENSE_FRONT',
  'LICENSE_BACK',
  'BLUEBOOK_OWNER',
  'BLUEBOOK_RENEWAL',
  'VEHICLE_PHOTO',
  'OTHER',
];

String kycDocumentKindLabel(String kind) => switch (kind) {
  'LICENSE_FRONT' => 'Driving licence (front)',
  'LICENSE_BACK' => 'Driving licence (back)',
  'BLUEBOOK_OWNER' => 'Blue book – owner page',
  'BLUEBOOK_RENEWAL' => 'Blue book – renewal/tax page',
  'VEHICLE_PHOTO' => 'Vehicle photo (plate visible)',
  'CITIZENSHIP_FRONT' => 'Citizenship (front)',
  'CITIZENSHIP_BACK' => 'Citizenship (back)',
  'OTHER' => 'Other document',
  _ => kind,
};

/// Vehicle types that need licence, blue book, plate and vehicle photo.
bool kycIsMotorVehicle(String? vehicleType) => const {'MOTORBIKE', 'CAR', 'VAN', 'TRUCK'}.contains(vehicleType);

/// Document kinds a rider must upload before submitting.
List<String> kycRequiredDocumentKinds(String? vehicleType) => [
  'CITIZENSHIP_FRONT',
  if (kycIsMotorVehicle(vehicleType)) ...['LICENSE_FRONT', 'BLUEBOOK_OWNER', 'VEHICLE_PHOTO'],
];

class KycDocument {
  const KycDocument({required this.id, required this.kind, required this.assetId, this.url, this.note, this.createdAt});

  factory KycDocument.fromJson(Map<String, dynamic> json) => KycDocument(
    id: json['id'] as String? ?? '',
    kind: json['kind'] as String? ?? 'OTHER',
    assetId: json['assetId'] as String,
    url: json['url'] as String?,
    note: json['note'] as String?,
    createdAt: _date(json['createdAt']),
  );

  final String id;
  final String kind;
  final String assetId;

  /// Temporary signed URL.
  final String? url;
  final String? note;
  final DateTime? createdAt;
}

class KycVehicle {
  const KycVehicle({required this.type, this.plateNumber});

  factory KycVehicle.fromJson(Map<String, dynamic> json) =>
      KycVehicle(type: json['type'] as String? ?? 'MOTORBIKE', plateNumber: json['plateNumber'] as String?);

  /// VehicleType enum value, e.g. MOTORBIKE.
  final String type;
  final String? plateNumber;
}

class KycUser {
  const KycUser({required this.id, required this.name, required this.phoneNumber, this.email, this.shopName, required this.role});

  factory KycUser.fromJson(Map<String, dynamic> json) => KycUser(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    phoneNumber: json['phoneNumber'] as String? ?? '',
    email: json['email'] as String?,
    shopName: json['shopName'] as String?,
    role: json['role'] as String? ?? 'CUSTOMER',
  );

  final String id;
  final String name;
  final String phoneNumber;
  final String? email;
  final String? shopName;
  final String role;
}

class OrderRule {
  const OrderRule({
    required this.mode,
    required this.limit,
    required this.period,
    required this.isOverride,
    required this.verified,
    required this.used,
    this.remaining,
    required this.canCreateOrder,
    this.message,
  });

  factory OrderRule.fromJson(Map<String, dynamic> json) => OrderRule(
    mode: json['mode'] as String? ?? 'OFF',
    limit: (json['limit'] as num?)?.toInt() ?? 0,
    period: json['period'] as String? ?? 'TOTAL',
    isOverride: json['isOverride'] == true,
    verified: json['verified'] == true,
    used: (json['used'] as num?)?.toInt() ?? 0,
    remaining: (json['remaining'] as num?)?.toInt(),
    canCreateOrder: json['canCreateOrder'] != false,
    message: json['message'] as String?,
  );

  final String mode;
  final int limit;
  final String period;
  final bool isOverride;
  final bool verified;
  final int used;

  /// Orders left; null = unlimited.
  final int? remaining;
  final bool canCreateOrder;
  final String? message;
}

class Kyc {
  const Kyc({
    required this.userId,
    required this.user,
    this.legalName,
    this.businessName,
    this.taxIdType,
    this.taxIdNumber,
    this.profileImageAssetId,
    this.profileImageUrl,
    this.taxDocImageAssetId,
    this.taxDocImageUrl,
    this.citizenshipNumber,
    this.licenseNumber,
    this.licenseCategory,
    this.licenseExpiry,
    this.blueBookNumber,
    this.vehicleModel,
    this.vehicle,
    this.documents = const [],
    required this.status,
    this.submittedAt,
    this.verifiedAt,
    this.verifiedByName,
    this.rejectionReason,
    this.adminNotes,
    this.updatedAt,
    this.orderRule,
  });

  factory Kyc.fromJson(Map<String, dynamic> json) {
    final verifiedBy = json['verifiedBy'];
    final rule = json['orderRule'];
    final vehicle = json['vehicle'];
    final docs = json['documents'];
    return Kyc(
      userId: json['userId'] as String,
      user: KycUser.fromJson(json['user'] as Map<String, dynamic>),
      legalName: json['legalName'] as String?,
      businessName: json['businessName'] as String?,
      taxIdType: json['taxIdType'] as String?,
      taxIdNumber: json['taxIdNumber'] as String?,
      profileImageAssetId: json['profileImageAssetId'] as String?,
      profileImageUrl: json['profileImageUrl'] as String?,
      taxDocImageAssetId: json['taxDocImageAssetId'] as String?,
      taxDocImageUrl: json['taxDocImageUrl'] as String?,
      citizenshipNumber: json['citizenshipNumber'] as String?,
      licenseNumber: json['licenseNumber'] as String?,
      licenseCategory: json['licenseCategory'] as String?,
      licenseExpiry: json['licenseExpiry'] as String?,
      blueBookNumber: json['blueBookNumber'] as String?,
      vehicleModel: json['vehicleModel'] as String?,
      vehicle: vehicle is Map<String, dynamic> ? KycVehicle.fromJson(vehicle) : null,
      documents: docs is List ? docs.whereType<Map<String, dynamic>>().map(KycDocument.fromJson).toList() : const [],
      status: json['status'] as String? ?? 'NOT_SUBMITTED',
      submittedAt: _date(json['submittedAt']),
      verifiedAt: _date(json['verifiedAt']),
      verifiedByName: verifiedBy is Map ? verifiedBy['name'] as String? : null,
      rejectionReason: json['rejectionReason'] as String?,
      adminNotes: json['adminNotes'] as String?,
      updatedAt: _date(json['updatedAt']),
      orderRule: rule is Map<String, dynamic> ? OrderRule.fromJson(rule) : null,
    );
  }

  final String userId;
  final KycUser user;
  final String? legalName;
  final String? businessName;

  /// `PAN` or `VAT`.
  final String? taxIdType;
  final String? taxIdNumber;
  final String? profileImageAssetId;
  final String? profileImageUrl;
  final String? taxDocImageAssetId;
  final String? taxDocImageUrl;

  // Rider KYC.
  final String? citizenshipNumber;
  final String? licenseNumber;

  /// e.g. "A, K".
  final String? licenseCategory;

  /// YYYY-MM-DD.
  final String? licenseExpiry;
  final String? blueBookNumber;
  final String? vehicleModel;

  /// Non-null only for riders.
  final KycVehicle? vehicle;
  final List<KycDocument> documents;

  bool get isRider => user.role == 'RIDER';

  /// NOT_SUBMITTED | PENDING | VERIFIED | REJECTED
  final String status;
  final DateTime? submittedAt;
  final DateTime? verifiedAt;
  final String? verifiedByName;
  final String? rejectionReason;
  final String? adminNotes;
  final DateTime? updatedAt;
  final OrderRule? orderRule;
}

class KycPage {
  const KycPage({required this.data, required this.page, required this.totalPages, required this.total, required this.statusCounts});

  factory KycPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    final counts = json['statusCounts'] as Map<String, dynamic>? ?? const {};
    return KycPage(
      data: (json['data'] as List).map((e) => Kyc.fromJson(e as Map<String, dynamic>)).toList(),
      page: (meta['page'] as num?)?.toInt() ?? 1,
      totalPages: (meta['totalPages'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? 0,
      statusCounts: counts.map((k, v) => MapEntry(k, (v as num).toInt())),
    );
  }

  final List<Kyc> data;
  final int page;
  final int totalPages;
  final int total;
  final Map<String, int> statusCounts;
}

class KycSettings {
  const KycSettings({required this.orderMode, required this.orderLimit, required this.limitPeriod, this.blockMessage});

  factory KycSettings.fromJson(Map<String, dynamic> json) => KycSettings(
    orderMode: json['orderMode'] as String? ?? 'OFF',
    orderLimit: (json['orderLimit'] as num?)?.toInt() ?? 0,
    limitPeriod: json['limitPeriod'] as String? ?? 'TOTAL',
    blockMessage: json['blockMessage'] as String?,
  );

  final String orderMode;
  final int orderLimit;
  final String limitPeriod;
  final String? blockMessage;
}
