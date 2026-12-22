/// Which end of a shipment a location is for. Admins can switch places,
/// levels, landmarks, zones and the ways of entering an address on or off
/// per leg.
enum LocationLeg {
  pickup('pickup', 'PICKUP'),
  delivery('delivery', 'DELIVERY');

  const LocationLeg(this.query, this.json);

  /// `?for=` value.
  final String query;

  /// Body value (`POST /places/check`).
  final String json;

  static LocationLeg? fromJson(Object? v) => switch (v) {
        'PICKUP' => LocationLeg.pickup,
        'DELIVERY' => LocationLeg.delivery,
        _ => null,
      };
}

/// `POST /places/check` answer. [reason] is ready to show the customer.
class LocationAvailability {
  const LocationAvailability({required this.available, this.reason, this.zoneId});

  factory LocationAvailability.fromJson(Map<String, dynamic> json) => LocationAvailability(
        available: json['available'] as bool? ?? true,
        reason: json['reason'] as String?,
        zoneId: json['zoneId'] as String?,
      );

  final bool available;
  final String? reason;
  final String? zoneId;
}

/// Admin-built location list ("pick from list"), see `GET /places/public`.
class PlaceLevel {
  const PlaceLevel({
    required this.depth,
    required this.name,
    required this.isVisible,
    required this.isRequired,
    this.pickupEnabled = true,
    this.deliveryEnabled = true,
  });

  factory PlaceLevel.fromJson(Map<String, dynamic> json) => PlaceLevel(
        depth: (json['depth'] as num).toInt(),
        name: json['name'] as String,
        isVisible: json['isVisible'] as bool? ?? true,
        isRequired: json['isRequired'] as bool? ?? false,
        pickupEnabled: json['pickupEnabled'] as bool? ?? true,
        deliveryEnabled: json['deliveryEnabled'] as bool? ?? true,
      );

  final int depth;
  final String name;
  final bool isVisible;
  final bool isRequired;

  /// Offered when picking a pickup / delivery location.
  final bool pickupEnabled;
  final bool deliveryEnabled;

  PlaceLevel copyWith({
    String? name,
    bool? isVisible,
    bool? isRequired,
    int? depth,
    bool? pickupEnabled,
    bool? deliveryEnabled,
  }) =>
      PlaceLevel(
        depth: depth ?? this.depth,
        name: name ?? this.name,
        isVisible: isVisible ?? this.isVisible,
        isRequired: isRequired ?? this.isRequired,
        pickupEnabled: pickupEnabled ?? this.pickupEnabled,
        deliveryEnabled: deliveryEnabled ?? this.deliveryEnabled,
      );

  // The leg switches go back too: the server defaults missing ones to on.
  Map<String, dynamic> toJson() => {
        'depth': depth,
        'name': name,
        'isVisible': isVisible,
        'isRequired': isRequired,
        'pickupEnabled': pickupEnabled,
        'deliveryEnabled': deliveryEnabled,
      };
}

String placeLevelName(List<PlaceLevel> levels, int depth) {
  for (final l in levels) {
    if (l.depth == depth) return l.name;
  }
  return 'Level ${depth + 1}';
}

class PublicPlace {
  const PublicPlace({
    required this.id,
    this.parentId,
    required this.depth,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.pickupEnabled = true,
    this.deliveryEnabled = true,
  });

  factory PublicPlace.fromJson(Map<String, dynamic> json) => PublicPlace(
        id: json['id'] as String,
        parentId: json['parentId'] as String?,
        depth: (json['depth'] as num).toInt(),
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        pickupEnabled: json['pickupEnabled'] as bool? ?? true,
        deliveryEnabled: json['deliveryEnabled'] as bool? ?? true,
      );

  final String id;
  final String? parentId;
  final int depth;
  final String name;
  final double latitude;
  final double longitude;

  /// Pickable for that leg (own and parents switched on, level offered).
  final bool pickupEnabled;
  final bool deliveryEnabled;
}

/// `GET /places/public[?for=leg]`. With a leg, the switches are that leg's
/// and [levels] / [nodes] only hold what is offered for it.
class PublicPlaces {
  const PublicPlaces({
    this.leg,
    required this.mapEnabled,
    this.manualEnabled = false,
    required this.listEnabled,
    required this.landmarkEnabled,
    required this.landmarkRequired,
    required this.levels,
    required this.nodes,
  });

  factory PublicPlaces.fromJson(Map<String, dynamic> json) {
    final s = json['settings'] as Map<String, dynamic>;
    return PublicPlaces(
      leg: LocationLeg.fromJson(json['leg']),
      mapEnabled: s['mapEnabled'] as bool,
      manualEnabled: s['manualEnabled'] as bool? ?? false,
      listEnabled: s['listEnabled'] as bool,
      landmarkEnabled: s['landmarkEnabled'] as bool,
      landmarkRequired: s['landmarkRequired'] as bool,
      levels: (json['levels'] as List).map((e) => PlaceLevel.fromJson(e as Map<String, dynamic>)).toList(),
      nodes: (json['nodes'] as List).map((e) => PublicPlace.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  /// Used when the settings can't be loaded: behave like before (map only).
  static const fallback = PublicPlaces(
    mapEnabled: true,
    listEnabled: false,
    landmarkEnabled: true,
    landmarkRequired: false,
    levels: [],
    nodes: [],
  );

  /// Leg the list was filtered for (null: global switches, every place).
  final LocationLeg? leg;

  /// Drop a pin on the map.
  final bool mapEnabled;

  /// Type the address by hand, with GPS for the coordinates.
  final bool manualEnabled;

  /// Pick from the admin's place list.
  final bool listEnabled;
  final bool landmarkEnabled;
  final bool landmarkRequired;
  final List<PlaceLevel> levels;
  final List<PublicPlace> nodes;

  /// Same switches and list, for [leg] (the fallback has none of its own).
  PublicPlaces withLeg(LocationLeg? leg) => PublicPlaces(
        leg: leg,
        mapEnabled: mapEnabled,
        manualEnabled: manualEnabled,
        listEnabled: listEnabled,
        landmarkEnabled: landmarkEnabled,
        landmarkRequired: landmarkRequired,
        levels: levels,
        nodes: nodes,
      );
}

/// Admin view of one place (row in the list editor).
class PlaceNode {
  const PlaceNode({
    required this.id,
    this.parentId,
    required this.depth,
    required this.name,
    this.code,
    required this.sortOrder,
    this.price,
    this.latitude,
    this.longitude,
    required this.isActive,
  });

  factory PlaceNode.fromJson(Map<String, dynamic> json) => PlaceNode(
        id: json['id'] as String,
        parentId: json['parentId'] as String?,
        depth: (json['depth'] as num).toInt(),
        name: json['name'] as String,
        code: json['code'] as String?,
        sortOrder: (json['sortOrder'] as num).toInt(),
        price: (json['price'] as num?)?.toDouble(),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        isActive: json['isActive'] as bool,
      );

  final String id;
  final String? parentId;
  final int depth;
  final String name;
  final String? code;
  final int sortOrder;
  final double? price;
  final double? latitude;
  final double? longitude;
  final bool isActive;
}

enum PlacePricingMode {
  center('CENTER', 'From one centre', 'Each place has its own rate; blank inherits the parent.'),
  route('ROUTE', 'Between places', 'Rate per pair of places; falls back to the place rate.'),
  off('OFF', 'Map distance', 'The list only fills the address.');

  const PlacePricingMode(this.json, this.label, this.hint);
  final String json;
  final String label;
  final String hint;

  static PlacePricingMode fromJson(String v) =>
      PlacePricingMode.values.firstWhere((m) => m.json == v, orElse: () => PlacePricingMode.center);
}

enum PlaceCenterCombine {
  deliveryOnly('DELIVERY_ONLY', "Delivery place's rate"),
  sum('SUM', 'Pickup + delivery'),
  max('MAX', 'Higher of the two');

  const PlaceCenterCombine(this.json, this.label);
  final String json;
  final String label;

  static PlaceCenterCombine fromJson(String v) =>
      PlaceCenterCombine.values.firstWhere((m) => m.json == v, orElse: () => PlaceCenterCombine.deliveryOnly);
}

class LocationSettings {
  const LocationSettings({
    required this.mapEnabled,
    required this.listEnabled,
    required this.landmarkEnabled,
    required this.landmarkRequired,
    required this.pricingMode,
    required this.centerCombine,
    required this.includedWeightKg,
    required this.extraPerKg,
  });

  factory LocationSettings.fromJson(Map<String, dynamic> json) => LocationSettings(
        mapEnabled: json['mapEnabled'] as bool,
        listEnabled: json['listEnabled'] as bool,
        landmarkEnabled: json['landmarkEnabled'] as bool,
        landmarkRequired: json['landmarkRequired'] as bool,
        pricingMode: PlacePricingMode.fromJson(json['pricingMode'] as String),
        centerCombine: PlaceCenterCombine.fromJson(json['centerCombine'] as String),
        includedWeightKg: (json['includedWeightKg'] as num).toDouble(),
        extraPerKg: (json['extraPerKg'] as num).toDouble(),
      );

  final bool mapEnabled;
  final bool listEnabled;
  final bool landmarkEnabled;
  final bool landmarkRequired;
  final PlacePricingMode pricingMode;
  final PlaceCenterCombine centerCombine;
  final double includedWeightKg;
  final double extraPerKg;
}

class PlacesAdmin {
  const PlacesAdmin({required this.settings, required this.levels, required this.nodes});

  factory PlacesAdmin.fromJson(Map<String, dynamic> json) => PlacesAdmin(
        settings: LocationSettings.fromJson(json['settings'] as Map<String, dynamic>),
        levels: (json['levels'] as List).map((e) => PlaceLevel.fromJson(e as Map<String, dynamic>)).toList(),
        nodes: (json['nodes'] as List).map((e) => PlaceNode.fromJson(e as Map<String, dynamic>)).toList(),
      );

  final LocationSettings settings;
  final List<PlaceLevel> levels;
  final List<PlaceNode> nodes;
}

class PlaceRoute {
  const PlaceRoute({
    required this.id,
    required this.fromNodeId,
    required this.toNodeId,
    required this.price,
    required this.bidirectional,
  });

  factory PlaceRoute.fromJson(Map<String, dynamic> json) => PlaceRoute(
        id: json['id'] as String,
        fromNodeId: json['fromNodeId'] as String,
        toNodeId: json['toNodeId'] as String,
        price: (json['price'] as num).toDouble(),
        bidirectional: json['bidirectional'] as bool,
      );

  final String id;
  final String fromNodeId;
  final String toNodeId;
  final double price;
  final bool bidirectional;
}
