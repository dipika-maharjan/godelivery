/// One of the signed-in account's API keys — secrets are never shown again
/// after creation. Matches `ApiKeyListItemResponseDto`.
class ApiKeyListItem {
  const ApiKeyListItem({
    required this.id,
    required this.name,
    required this.keyPrefix,
    required this.scopes,
    this.lastUsedAt,
    this.revokedAt,
    this.expiresAt,
    required this.createdAt,
  });

  factory ApiKeyListItem.fromJson(Map<String, dynamic> json) {
    return ApiKeyListItem(
      id: json['id'] as String,
      name: json['name'] as String,
      keyPrefix: json['keyPrefix'] as String,
      scopes: (json['scopes'] as List).cast<String>(),
      lastUsedAt: json['lastUsedAt'] == null
          ? null
          : DateTime.parse(json['lastUsedAt'] as String),
      revokedAt: json['revokedAt'] == null
          ? null
          : DateTime.parse(json['revokedAt'] as String),
      expiresAt: json['expiresAt'] == null
          ? null
          : DateTime.parse(json['expiresAt'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  final String id;
  final String name;
  final String keyPrefix;
  final List<String> scopes;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;
  final DateTime? expiresAt;
  final DateTime createdAt;
}

/// The one-time response to creating a key — [secret] is never shown again.
/// Matches `CreateApiKeyResponseDto`.
class CreatedApiKey {
  const CreatedApiKey({
    required this.id,
    required this.name,
    required this.keyPrefix,
    required this.secret,
    required this.scopes,
  });

  factory CreatedApiKey.fromJson(Map<String, dynamic> json) {
    return CreatedApiKey(
      id: json['id'] as String,
      name: json['name'] as String,
      keyPrefix: json['keyPrefix'] as String,
      secret: json['secret'] as String,
      scopes: (json['scopes'] as List).cast<String>(),
    );
  }

  final String id;
  final String name;
  final String keyPrefix;
  final String secret;
  final List<String> scopes;
}

/// A partner API token as admins see it (`AdminApiKeyDto`).
class AdminApiKey {
  const AdminApiKey({
    required this.id,
    required this.name,
    required this.keyPrefix,
    required this.scopes,
    this.lastUsedAt,
    this.revokedAt,
    this.expiresAt,
    required this.createdAt,
    required this.userId,
    required this.userName,
    this.userPhone,
    this.userShopName,
    required this.orderCount,
    this.partnerId,
    this.partnerName,
  });

  factory AdminApiKey.fromJson(Map<String, dynamic> json) {
    DateTime? d(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final user = (json['user'] as Map<String, dynamic>?) ?? const {};
    final partner = json['partner'] as Map<String, dynamic>?;
    return AdminApiKey(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      keyPrefix: json['keyPrefix'] as String? ?? '',
      scopes: ((json['scopes'] as List?) ?? const []).cast<String>(),
      lastUsedAt: d(json['lastUsedAt']),
      revokedAt: d(json['revokedAt']),
      expiresAt: d(json['expiresAt']),
      createdAt: d(json['createdAt']) ?? DateTime.now(),
      userId: user['id'] as String? ?? '',
      userName: user['name'] as String? ?? '',
      userPhone: user['phoneNumber'] as String?,
      userShopName: user['shopName'] as String?,
      orderCount: (json['orderCount'] as num?)?.toInt() ?? 0,
      partnerId: partner?['id'] as String?,
      partnerName: partner?['name'] as String?,
    );
  }

  final String id;
  final String name;
  final String keyPrefix;
  final List<String> scopes;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;
  final DateTime? expiresAt;
  final DateTime createdAt;
  final String userId;
  final String userName;
  final String? userPhone;
  final String? userShopName;
  final int orderCount;
  final String? partnerId;
  final String? partnerName;

  bool get isRevoked => revokedAt != null;
  bool get isExpired => expiresAt != null && expiresAt!.isBefore(DateTime.now());
}

/// A partner account a token can be issued for (`PartnerAccountDto`, trimmed).
class PartnerOption {
  const PartnerOption({required this.id, required this.name, required this.userId, required this.phoneNumber, required this.isActive});

  factory PartnerOption.fromJson(Map<String, dynamic> json) => PartnerOption(
    id: json['partnerId'] as String,
    name: json['name'] as String? ?? '',
    userId: json['userId'] as String? ?? '',
    phoneNumber: json['phoneNumber'] as String? ?? '',
    isActive: json['isActive'] as bool? ?? true,
  );

  final String id;
  final String name;
  final String userId;
  final String phoneNumber;
  final bool isActive;
}
