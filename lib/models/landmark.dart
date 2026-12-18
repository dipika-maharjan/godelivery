/// Listed landmark (`LandmarkDto`) — a named spot (temple, chowk, school…)
/// attached to a place-tree node at any level.
class Landmark {
  const Landmark({
    required this.id,
    this.placeNodeId,
    this.placePath,
    required this.name,
    required this.type,
    this.customType,
    this.typeLabel,
    required this.icon,
    this.latitude,
    this.longitude,
    this.distanceKm,
  });

  factory Landmark.fromJson(Map<String, dynamic> json) => Landmark(
    id: json['id'] as String,
    placeNodeId: json['placeNodeId'] as String?,
    placePath: json['placePath'] as String?,
    name: json['name'] as String,
    type: json['type'] as String? ?? 'OTHER',
    customType: json['customType'] as String?,
    typeLabel: json['typeLabel'] as String?,
    icon: (json['icon'] as String?) ?? (json['customIcon'] as String?) ?? '📍',
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
  );

  final String id;
  final String? placeNodeId;
  final String? placePath;
  final String name;
  final String type;

  /// Free text for type OTHER ("What is it?").
  final String? customType;

  /// Server label: [customType] for OTHER, else the type's label.
  final String? typeLabel;

  /// [typeLabel], else [customType], else null.
  String? get displayType => (typeLabel?.isNotEmpty ?? false)
      ? typeLabel
      : (customType?.isNotEmpty ?? false)
      ? customType
      : null;

  /// Emoji (own or the type's default).
  final String icon;
  final double? latitude;
  final double? longitude;
  final double? distanceKm;
}

/// `GET /places/landmark-types` entry.
class LandmarkType {
  const LandmarkType({required this.type, required this.label, required this.icon});

  factory LandmarkType.fromJson(Map<String, dynamic> json) => LandmarkType(
    type: json['type'] as String,
    label: json['label'] as String? ?? json['type'] as String,
    icon: json['icon'] as String? ?? '📍',
  );

  final String type;
  final String label;
  final String icon;
}

enum LandmarkStatus { pending, approved, rejected }

LandmarkStatus landmarkStatusFromJson(String? value) => switch (value) {
  'APPROVED' => LandmarkStatus.approved,
  'REJECTED' => LandmarkStatus.rejected,
  _ => LandmarkStatus.pending,
};

/// A rider's own landmark suggestion (`GET /places/landmarks/mine`).
class LandmarkSuggestion {
  const LandmarkSuggestion({
    required this.landmark,
    required this.status,
    this.rejectionReason,
    this.notes,
    this.createdAt,
  });

  factory LandmarkSuggestion.fromJson(Map<String, dynamic> json) =>
      LandmarkSuggestion(
        landmark: Landmark.fromJson(json),
        status: landmarkStatusFromJson(json['status'] as String?),
        rejectionReason: json['rejectionReason'] as String?,
        notes: json['notes'] as String?,
        createdAt: json['createdAt'] == null
            ? null
            : DateTime.tryParse(json['createdAt'] as String),
      );

  final Landmark landmark;
  final LandmarkStatus status;
  final String? rejectionReason;
  final String? notes;
  final DateTime? createdAt;
}
