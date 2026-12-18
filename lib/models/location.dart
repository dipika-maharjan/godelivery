/// Request-side location payload, matching `LocationInputDto`.
class LocationInput {
  const LocationInput({
    this.label,
    required this.addressLine,
    this.landmark,
    this.city,
    this.state,
    this.postalCode,
    this.country,
    required this.latitude,
    required this.longitude,
    this.placeId,
    this.formattedAddress,
    this.placeNodeId,
    this.landmarkId,
  });

  final String? label;
  final String addressLine;
  final String? landmark;
  final String? city;
  final String? state;
  final String? postalCode;
  final String? country;
  final double latitude;
  final double longitude;
  final String? placeId;
  final String? formattedAddress;
  /// Picked from the admin's place list instead of the map.
  final String? placeNodeId;

  /// A listed landmark picked from search; the server fills [landmark] from
  /// it. Leave null for a typed-in landmark (it becomes a pending suggestion).
  final String? landmarkId;

  Map<String, dynamic> toJson() {
    return {
      if (label != null) 'label': label,
      'addressLine': addressLine,
      if (landmark != null) 'landmark': landmark,
      if (city != null) 'city': city,
      if (state != null) 'state': state,
      if (postalCode != null) 'postalCode': postalCode,
      if (country != null) 'country': country,
      'latitude': latitude,
      'longitude': longitude,
      if (placeId != null) 'placeId': placeId,
      if (formattedAddress != null) 'formattedAddress': formattedAddress,
      if (placeNodeId != null) 'placeNodeId': placeNodeId,
      if (landmarkId != null) 'landmarkId': landmarkId,
    };
  }
}

/// Response-side location, matching `LocationResponseDto`.
class LocationResponse {
  const LocationResponse({
    required this.id,
    this.label,
    required this.addressLine,
    this.landmark,
    this.city,
    this.state,
    this.postalCode,
    this.country,
    required this.latitude,
    required this.longitude,
    this.placeNodeId,
    this.placePath,
    this.landmarkId,
  });

  factory LocationResponse.fromJson(Map<String, dynamic> json) {
    return LocationResponse(
      id: json['id'] as String,
      label: json['label'] as String?,
      addressLine: json['addressLine'] as String,
      landmark: json['landmark'] as String?,
      city: json['city'] as String?,
      state: json['state'] as String?,
      postalCode: json['postalCode'] as String?,
      country: json['country'] as String?,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      placeNodeId: json['placeNodeId'] as String?,
      placePath: json['placePath'] as String?,
      landmarkId: json['landmarkId'] as String?,
    );
  }

  final String id;
  final String? label;
  final String addressLine;
  final String? landmark;
  final String? city;
  final String? state;
  final String? postalCode;
  final String? country;
  final double latitude;
  final double longitude;
  final String? placeNodeId;
  final String? placePath;
  final String? landmarkId;
}
