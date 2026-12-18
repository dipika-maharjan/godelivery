/// Admin-side landmark / rate-centre / import models (`/places/*`).
library;

double? _n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
DateTime? _d(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

class AdminLandmarkType {
  AdminLandmarkType(Map<String, dynamic> j)
    : type = j['type'] as String,
      label = j['label'] as String? ?? j['type'] as String,
      icon = j['icon'] as String? ?? '📍';

  final String type;
  final String label;
  final String icon;
}

class AdminLandmark {
  AdminLandmark(Map<String, dynamic> j)
    : id = j['id'] as String,
      placeNodeId = j['placeNodeId'] as String?,
      placePath = j['placePath'] as String?,
      name = j['name'] as String? ?? '',
      type = j['type'] as String? ?? 'OTHER',
      customType = j['customType'] as String?,
      typeLabel = j['typeLabel'] as String?,
      icon = j['icon'] as String? ?? '📍',
      customIcon = j['customIcon'] as String?,
      latitude = _n(j['latitude']),
      longitude = _n(j['longitude']),
      notes = j['notes'] as String?,
      sortOrder = _i(j['sortOrder']),
      isActive = j['isActive'] as bool? ?? true,
      status = j['status'] as String? ?? 'APPROVED',
      source = j['source'] as String? ?? 'ADMIN',
      usageCount = _i(j['usageCount']),
      submittedByName = _m(j['submittedBy'])['name'] as String?,
      submittedByPhone = _m(j['submittedBy'])['phoneNumber'] as String?,
      submittedByRole = _m(j['submittedBy'])['role'] as String?,
      reviewedByName = _m(j['reviewedBy'])['name'] as String?,
      reviewedAt = _d(j['reviewedAt']),
      rejectionReason = j['rejectionReason'] as String?,
      createdAt = _d(j['createdAt']);

  final String id;
  final String? placeNodeId;
  final String? placePath;
  final String name;
  final String type;

  /// Free text for type OTHER ("What is it?").
  final String? customType;

  /// [customType] for OTHER, else the type's label (server-computed).
  final String? typeLabel;
  final String icon;
  final String? customIcon;
  final double? latitude;
  final double? longitude;
  final String? notes;
  final int sortOrder;
  final bool isActive;
  final String status;
  final String source;
  final int usageCount;
  final String? submittedByName;
  final String? submittedByPhone;
  final String? submittedByRole;
  final String? reviewedByName;
  final DateTime? reviewedAt;
  final String? rejectionReason;
  final DateTime? createdAt;
}

class AdminLandmarkSuggestion {
  AdminLandmarkSuggestion(Map<String, dynamic> j)
    : name = j['name'] as String? ?? '',
      placeNodeId = j['placeNodeId'] as String?,
      placePath = j['placePath'] as String?,
      count = _i(j['count']),
      latitude = _n(j['latitude']),
      longitude = _n(j['longitude']);

  final String name;
  final String? placeNodeId;
  final String? placePath;
  final int count;
  final double? latitude;
  final double? longitude;
}

class AdminRateCenter {
  AdminRateCenter(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['name'] as String? ?? '',
      code = j['code'] as String?,
      addressLine = j['addressLine'] as String?,
      latitude = _n(j['latitude']) ?? 0,
      longitude = _n(j['longitude']) ?? 0,
      baseCharge = _n(j['baseCharge']) ?? 0,
      perKmCharge = _n(j['perKmCharge']) ?? 0,
      minCharge = _n(j['minCharge']),
      maxCharge = _n(j['maxCharge']),
      roundTo = _n(j['roundTo']) ?? 1,
      isDefault = j['isDefault'] as bool? ?? false,
      isActive = j['isActive'] as bool? ?? true,
      notes = j['notes'] as String?,
      nodeCount = _i(j['nodeCount']);

  final String id;
  final String name;
  final String? code;
  final String? addressLine;
  final double latitude;
  final double longitude;
  final double baseCharge;
  final double perKmCharge;
  final double? minCharge;
  final double? maxCharge;
  final double roundTo;
  final bool isDefault;
  final bool isActive;
  final String? notes;
  final int nodeCount;
}

class AdminAppliedRate {
  AdminAppliedRate(Map<String, dynamic> j)
    : nodeId = j['nodeId'] as String? ?? '',
      name = j['name'] as String? ?? '',
      distanceKm = _n(j['distanceKm']),
      oldPrice = _n(j['oldPrice']),
      newPrice = _n(j['newPrice']);

  final String nodeId;
  final String name;
  final double? distanceKm;
  final double? oldPrice;
  final double? newPrice;
}

class AdminApplyRatesResult {
  AdminApplyRatesResult(Map<String, dynamic> j)
    : updated = _i(j['updated']),
      skipped = _i(j['skipped']),
      items = [for (final i in (j['items'] as List? ?? const [])) AdminAppliedRate(_m(i))];

  final int updated;
  final int skipped;
  final List<AdminAppliedRate> items;
}

class AdminPlacesImportResult {
  AdminPlacesImportResult(Map<String, dynamic> j)
    : nodesCreated = _i(j['nodesCreated']),
      nodesUpdated = _i(j['nodesUpdated']),
      landmarksCreated = _i(j['landmarksCreated']),
      landmarksUpdated = _i(j['landmarksUpdated']),
      centersCreated = _i(j['centersCreated']),
      errors = [for (final e in (j['errors'] as List? ?? const [])) '$e'];

  final int nodesCreated;
  final int nodesUpdated;
  final int landmarksCreated;
  final int landmarksUpdated;
  final int centersCreated;
  final List<String> errors;
}
