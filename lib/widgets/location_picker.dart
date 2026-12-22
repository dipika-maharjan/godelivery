import 'dart:async';

// baato_maps re-exports maplibre_gl (LatLng, LatLngBounds, CameraTargetBounds,
// ...) unprefixed; flutter_map has its own distinct LatLngBounds, so that one
// name is hidden here and pulled back in with a prefix just for the OSM path.
import 'package:baato_maps/baato_maps.dart' hide LatLngBounds;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:galli_maps_package/galli_maps_package.dart' as galli;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as mlg show LatLngBounds;

import '../core/constants/nepal_geo.dart';
import '../core/maps/map_provider_resolver.dart';
import '../core/maps/photon_search.dart';
import '../core/theme/app_theme.dart';
import '../data/places_repository.dart';
import '../models/place.dart';
import 'landmark_field.dart';
import 'place_list_picker_page.dart';

/// A location picked by the user, independent of which map provider
/// produced it.
class PickedLocation {
  const PickedLocation({
    required this.latitude,
    required this.longitude,
    this.name,
    this.address,
    this.placeNodeId,
    this.landmark,
    this.landmarkId,
  });

  final double latitude;
  final double longitude;
  final String? name;
  final String? address;

  /// Set when picked from the admin's place list (then [address] is the place path).
  final String? placeNodeId;
  final String? landmark;

  /// Set when [landmark] is a listed landmark picked from search.
  final String? landmarkId;

  PickedLocation copyWith({double? latitude, double? longitude}) => PickedLocation(
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    name: name,
    address: address,
    placeNodeId: placeNodeId,
    landmark: landmark,
    landmarkId: landmarkId,
  );
}

const _outOfAreaMessage =
    'GoDelivery only serves the Kathmandu valley right now. Please pick a '
    'location within Kathmandu, Lalitpur, or Bhaktapur.';

/// Why [leg] can't use this place / landmark / point (server text, ready
/// for the customer), or null when it can. Also null without a leg or when
/// the check can't run: the server checks again when the location is saved.
Future<String?> locationLegRefusal(
  BuildContext context,
  LocationLeg? leg, {
  String? placeNodeId,
  String? landmarkId,
  double? latitude,
  double? longitude,
}) async {
  if (leg == null) return null;
  try {
    final repo = ProviderScope.containerOf(context, listen: false).read(placesRepositoryProvider);
    final result = await repo.checkAvailability(
      leg: leg,
      placeNodeId: placeNodeId,
      landmarkId: landmarkId,
      latitude: latitude,
      longitude: longitude,
    );
    if (result.available) return null;
    return result.reason ?? 'This location is not available for ${leg.query}.';
  } catch (_) {
    return null;
  }
}

/// How the map picker behaves.
class _MapPickerOptions {
  const _MapPickerOptions({
    this.title = 'Choose location',
    this.askLandmark = false,
    this.landmarkRequired = false,
    this.fineTune = false,
    this.leg,
  });

  final String title;
  final bool askLandmark;
  final bool landmarkRequired;

  /// Pickup or delivery: landmark search and the availability check follow
  /// it. Null (admin / rider screens) skips the check.
  final LocationLeg? leg;

  /// Adjusting the pin of a list-picked place: keeps the address (place
  /// path), place node and landmark; only the coordinates change.
  final bool fineTune;
}

/// Full-screen picker: routes to Baato, Galli, or OpenStreetMap depending on
/// which provider's monthly quota (see `AppConfig`) is still available.
class LocationPicker {
  LocationPicker._();

  /// Offers the admin's place list, the map and/or typing the address,
  /// following the location settings for [leg] (`allowAll` — admin screens —
  /// always offers list and map). With a [leg] only the places, levels and
  /// landmarks offered for it are shown and the pick is checked against it.
  static Future<PickedLocation?> pickLocation(
    BuildContext context, {
    PickedLocation? initialLocation,
    bool allowAll = false,
    bool askLandmark = true,
    LocationLeg? leg,
  }) async {
    PublicPlaces places = PublicPlaces.fallback.withLeg(leg);
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      places = await container.read(publicPlacesProvider(leg).future);
    } catch (_) {}
    if (!context.mounted) return null;
    final listOn = places.nodes.isNotEmpty && (places.listEnabled || allowAll);
    final manualOn = !allowAll && places.manualEnabled;
    final mapOn = allowAll || places.mapEnabled || (!listOn && !manualOn);
    final modes = [if (listOn) 'list', if (mapOn) 'map', if (manualOn) 'manual'];

    var mode = modes.first;
    if (modes.length > 1) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (listOn)
                ListTile(
                  leading: const Icon(LucideIcons.listTree),
                  title: const Text('Choose from list'),
                  subtitle: const Text('Pick your area, then fine-tune the pin'),
                  onTap: () => Navigator.of(context).pop('list'),
                ),
              if (mapOn)
                ListTile(
                  leading: const Icon(LucideIcons.mapPin),
                  title: const Text('Pick on map'),
                  subtitle: const Text('Move the map under the pin to the exact spot'),
                  onTap: () => Navigator.of(context).pop('map'),
                ),
              if (manualOn)
                ListTile(
                  leading: const Icon(LucideIcons.keyboard),
                  title: const Text('Type the address'),
                  subtitle: const Text('Enter it by hand; your GPS marks the spot'),
                  onTap: () => Navigator.of(context).pop('manual'),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (choice == null || !context.mounted) return null;
      mode = choice;
    }
    final options = _MapPickerOptions(
      askLandmark: askLandmark && places.landmarkEnabled,
      landmarkRequired: places.landmarkEnabled && places.landmarkRequired,
      leg: leg,
    );
    if (mode == 'manual') {
      return Navigator.of(context).push<PickedLocation>(
        MaterialPageRoute(
          builder: (_) => _ManualLocationPage(initialLocation: initialLocation, options: options),
        ),
      );
    }
    if (mode == 'list') {
      return Navigator.of(context).push<PickedLocation>(
        MaterialPageRoute(
          builder: (_) => PlaceListPickerPage(
            places: places,
            initial: initialLocation,
            askLandmark: askLandmark,
          ),
        ),
      );
    }
    return _pickOnMap(context, initialLocation, options);
  }

  /// Map only, starting at [initial]: lets the user drag the map under the
  /// pin to correct the exact spot. Keeps the address, place node and
  /// landmark of [initial] — only the coordinates change. With a [leg] the
  /// new spot is checked against it.
  static Future<PickedLocation?> adjustPin(
    BuildContext context,
    PickedLocation initial, {
    LocationLeg? leg,
  }) => _pickOnMap(
    context,
    initial,
    _MapPickerOptions(title: 'Adjust pin', fineTune: true, leg: leg),
  );

  static Future<PickedLocation?> _pickOnMap(
    BuildContext context,
    PickedLocation? initialLocation,
    _MapPickerOptions options,
  ) async {
    final provider = await MapProviderResolver.resolveActiveProvider();
    await MapProviderResolver.recordUse(provider);
    if (!context.mounted) return null;
    switch (provider) {
      case MapProviderKind.baato:
        return Navigator.of(context).push<PickedLocation>(
          MaterialPageRoute(
            builder: (_) => _BaatoLocationPickerPage(
              initialLocation: initialLocation,
              options: options,
            ),
          ),
        );
      case MapProviderKind.galli:
        return _pickWithGalli(context, initialLocation, options);
      case MapProviderKind.osm:
        return Navigator.of(context).push<PickedLocation>(
          MaterialPageRoute(
            builder: (_) => _OsmLocationPickerPage(
              initialLocation: initialLocation,
              options: options,
            ),
          ),
        );
    }
  }
}

/// Small (~150px) static, non-interactive preview of a picked location, used
/// on review/summary screens. Doesn't count against any provider's monthly
/// quota — only the interactive picker does.
class LocationPreview extends StatelessWidget {
  const LocationPreview({required this.location, super.key});

  final PickedLocation location;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 150,
        child: FutureBuilder<MapProviderKind>(
          future: MapProviderResolver.resolveActiveProvider(),
          builder: (context, snapshot) {
            final provider = snapshot.data;
            if (provider == null) {
              return ColoredBox(color: context.colors.cardAlt);
            }
            switch (provider) {
              case MapProviderKind.baato:
                return _BaatoStaticPreview(location: location);
              case MapProviderKind.galli:
                return galli.GalliLocationViewScreen(
                  locations: [
                    galli.GalliMapLocation(
                      latitude: location.latitude,
                      longitude: location.longitude,
                      name: location.name,
                      address: location.address,
                    ),
                  ],
                  showBackButton: false,
                );
              case MapProviderKind.osm:
                return _OsmStaticPreview(location: location);
            }
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared centre-pin picker logic
// ---------------------------------------------------------------------------

/// Device geocoder fallback: "name, street, locality, area".
Future<String?> _deviceReverseGeocode(double latitude, double longitude) async {
  try {
    final places = await placemarkFromCoordinates(latitude, longitude);
    if (places.isEmpty) return null;
    final place = places.first;
    final parts = [
      place.name,
      place.street,
      place.locality,
      place.administrativeArea,
    ].where((part) => part != null && part.trim().isNotEmpty).toSet();
    return parts.isEmpty ? null : parts.join(', ');
  } catch (_) {
    return null;
  }
}

Future<Position?> _currentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return await Geolocator.getCurrentPosition();
  } catch (_) {
    return null;
  }
}

/// The pin stays fixed at the centre of the map; the user pans the map under
/// it (or taps a spot to fly there). Each time the map settles the centre is
/// taken as the location and reverse-geocoded — unless the user has typed
/// their own address.
abstract class _CenterPinPickerState<T extends StatefulWidget> extends State<T> {
  PickedLocation? get initialLocation;
  _MapPickerOptions get options;

  late double selectedLat;
  late double selectedLng;
  String? address;
  bool addressEdited = false;
  bool editingAddress = false;
  bool moving = false;
  bool locating = false;
  bool geocoding = false;
  LandmarkValue landmark = LandmarkValue.empty;
  final addressController = TextEditingController();
  int _geocodeSeq = 0;
  bool _skipNextGeocode = false;

  /// Why the leg can't use the spot under the pin (server text), if so.
  String? legWarning;
  int _legSeq = 0;
  bool confirming = false;

  bool get insideArea => NepalGeo.isWithinKathmanduValley(selectedLat, selectedLng);

  /// Moves the map so its centre is at the given point.
  Future<void> moveCamera(double latitude, double longitude);

  /// Provider-specific reverse geocoding (falls back to the device geocoder).
  Future<String?> reverseGeocode(double latitude, double longitude) =>
      _deviceReverseGeocode(latitude, longitude);

  bool get hasValidInitial {
    final i = initialLocation;
    return i != null && NepalGeo.isWithinKathmanduValley(i.latitude, i.longitude);
  }

  void initPicker() {
    final initial = initialLocation;
    if (hasValidInitial) {
      selectedLat = initial!.latitude;
      selectedLng = initial.longitude;
      address = initial.address ?? initial.name;
      // Don't overwrite an address the user already has on the first settle.
      _skipNextGeocode = address != null;
    } else {
      selectedLat = NepalGeo.defaultMapCenter.$1;
      selectedLng = NepalGeo.defaultMapCenter.$2;
    }
    if (options.fineTune) addressEdited = true;
    if (initial != null) {
      landmark = LandmarkValue(text: initial.landmark ?? '', id: initial.landmarkId);
    }
    addressController.text = address ?? '';
    if (!hasValidInitial) unawaited(useCurrentLocation());
  }

  @override
  void dispose() {
    addressController.dispose();
    super.dispose();
  }

  /// Called when the map stops moving with its centre at the given point.
  Future<void> onSettled(double latitude, double longitude) async {
    if (!mounted) return;
    setState(() {
      moving = false;
      selectedLat = latitude;
      selectedLng = longitude;
    });
    if (!insideArea) return;
    unawaited(refreshLegCheck());
    if (_skipNextGeocode) {
      _skipNextGeocode = false;
      return;
    }
    if (addressEdited) return;
    final seq = ++_geocodeSeq;
    setState(() => geocoding = true);
    final resolved = await reverseGeocode(latitude, longitude);
    if (!mounted || seq != _geocodeSeq) return;
    setState(() {
      geocoding = false;
      if (resolved != null && !addressEdited) {
        address = resolved;
        addressController.text = resolved;
      }
    });
  }

  /// Checks the spot under the pin against the leg and shows why not.
  Future<void> refreshLegCheck() async {
    if (options.leg == null) return;
    final seq = ++_legSeq;
    final reason = await locationLegRefusal(
      context,
      options.leg,
      placeNodeId: options.fineTune ? initialLocation?.placeNodeId : null,
      latitude: selectedLat,
      longitude: selectedLng,
    );
    if (!mounted || seq != _legSeq) return;
    setState(() => legWarning = reason);
  }

  void onMoveStarted() {
    if (!moving && mounted) setState(() => moving = true);
  }

  /// Flies to a search result; its label becomes the address.
  Future<void> goTo(double latitude, double longitude, {String? label}) async {
    if (!NepalGeo.isWithinKathmanduValley(latitude, longitude)) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(_outOfAreaMessage)));
      }
      return;
    }
    if (label != null && !addressEdited) {
      _skipNextGeocode = true;
      setState(() {
        address = label;
        addressController.text = label;
      });
    }
    await moveCamera(latitude, longitude);
  }

  Future<void> useCurrentLocation() async {
    if (locating) return;
    setState(() => locating = true);
    try {
      final position = await _currentPosition();
      if (position == null) {
        if (mounted && hasValidInitial) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not get your location.')),
          );
        }
        return;
      }
      await goTo(position.latitude, position.longitude);
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> confirm() async {
    if (confirming) return;
    if (!insideArea) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(_outOfAreaMessage)));
      return;
    }
    if (options.askLandmark && options.landmarkRequired && landmark.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the nearest landmark.')),
      );
      return;
    }
    final initial = initialLocation;
    if (options.leg != null) {
      setState(() => confirming = true);
      final lat = selectedLat;
      final lng = selectedLng;
      final reason = await locationLegRefusal(
        context,
        options.leg,
        placeNodeId: options.fineTune ? initial?.placeNodeId : null,
        landmarkId: options.askLandmark ? landmark.id : initial?.landmarkId,
        latitude: lat,
        longitude: lng,
      );
      if (!mounted) return;
      setState(() {
        confirming = false;
        if (lat == selectedLat && lng == selectedLng) legWarning = reason;
      });
      if (reason != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
        return;
      }
    }
    if (options.fineTune && initial != null) {
      Navigator.of(context).pop(
        initial.copyWith(latitude: selectedLat, longitude: selectedLng),
      );
      return;
    }
    final typed = addressController.text.trim();
    final finalAddress = addressEdited && typed.isNotEmpty ? typed : address;
    Navigator.of(context).pop(
      PickedLocation(
        latitude: selectedLat,
        longitude: selectedLng,
        name: finalAddress,
        address: finalAddress,
        landmark: options.askLandmark
            ? (landmark.isEmpty ? null : landmark.text.trim())
            : initial?.landmark,
        landmarkId: options.askLandmark
            ? (landmark.isEmpty ? null : landmark.id)
            : initial?.landmarkId,
      ),
    );
  }

  List<Widget> appBarActions() => [
    IconButton(
      tooltip: 'Use my location',
      onPressed: locating ? null : useCurrentLocation,
      icon: locating
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(LucideIcons.locateFixed, size: 19),
    ),
    TextButton(onPressed: confirming ? null : confirm, child: const Text('OK')),
  ];

  /// Fixed pin drawn over the map centre (its tip marks the spot).
  Widget centerPin() {
    return IgnorePointer(
      child: Center(
        child: Transform.translate(
          offset: const Offset(0, -22),
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 150),
            offset: moving ? const Offset(0, -0.25) : Offset.zero,
            child: const Icon(
              Icons.location_on,
              size: 44,
              color: AppColors.danger,
              shadows: [Shadow(blurRadius: 6, color: Colors.black38)],
            ),
          ),
        ),
      ),
    );
  }

  Widget bottomCard() {
    return Positioned(
      left: 12,
      right: 12,
      bottom: 16,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FloatingActionButton.small(
              heroTag: null,
              tooltip: 'My location',
              onPressed: locating ? null : useCurrentLocation,
              child: locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.locateFixed, size: 18),
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.mapPin,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            options.fineTune
                                ? 'Move the map so the pin sits on the exact spot'
                                : 'Move the map or tap to place the pin',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        if (!options.fineTune)
                          IconButton(
                            tooltip: editingAddress ? 'Done' : 'Edit address',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() {
                              editingAddress = !editingAddress;
                              if (editingAddress) addressController.text = address ?? '';
                            }),
                            icon: Icon(
                              editingAddress ? LucideIcons.check : LucideIcons.pencil,
                              size: 16,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (!insideArea)
                      const Text(
                        _outOfAreaMessage,
                        style: TextStyle(color: AppColors.danger, fontSize: 12.5),
                      )
                    else if (editingAddress)
                      TextField(
                        controller: addressController,
                        autofocus: true,
                        maxLines: 2,
                        minLines: 1,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Type the address',
                          helperText: 'Moving the pin keeps your typed address',
                        ),
                        onChanged: (v) {
                          final text = v.trim();
                          addressEdited = text.isNotEmpty;
                          if (text.isNotEmpty) address = text;
                        },
                      )
                    else
                      Text(
                        geocoding
                            ? 'Finding address…'
                            : address ??
                                  '${selectedLat.toStringAsFixed(5)}, ${selectedLng.toStringAsFixed(5)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (insideArea && legWarning != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        legWarning!,
                        style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
                      ),
                    ],
                    if (options.askLandmark) ...[
                      const SizedBox(height: 10),
                      LandmarkField(
                        dense: true,
                        leg: options.leg,
                        value: landmark,
                        latitude: selectedLat,
                        longitude: selectedLng,
                        isRequired: options.landmarkRequired,
                        onChanged: (v) => setState(() => landmark = v),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: insideArea && !moving && !confirming && legWarning == null
                            ? confirm
                            : null,
                        child: Text(options.fineTune ? 'Use this pin' : 'Confirm location'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Baato
// ---------------------------------------------------------------------------

class _BaatoStaticPreview extends StatelessWidget {
  const _BaatoStaticPreview({required this.location});

  final PickedLocation location;

  @override
  Widget build(BuildContext context) {
    final position = BaatoCoordinate(
      latitude: location.latitude,
      longitude: location.longitude,
    );
    return IgnorePointer(
      child: BaatoMap(
        initialPosition: position,
        initialZoom: 15,
        zoomGesturesEnabled: false,
        scrollGesturesEnabled: false,
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
        compassEnabled: false,
        onMapCreated: (controller) {
          controller.markerManager.addMarker(
            BaatoSymbolOption(geometry: position),
          );
        },
      ),
    );
  }
}

class _BaatoLocationPickerPage extends StatefulWidget {
  const _BaatoLocationPickerPage({this.initialLocation, required this.options});

  final PickedLocation? initialLocation;
  final _MapPickerOptions options;

  @override
  State<_BaatoLocationPickerPage> createState() =>
      _BaatoLocationPickerPageState();
}

class _BaatoLocationPickerPageState
    extends _CenterPinPickerState<_BaatoLocationPickerPage> {
  static final _bounds = mlg.LatLngBounds(
    southwest: LatLng(NepalGeo.minLatitude, NepalGeo.minLongitude),
    northeast: LatLng(NepalGeo.maxLatitude, NepalGeo.maxLongitude),
  );

  BaatoMapController? _mapController;
  late final BaatoCoordinate _initialCenter;
  BaatoCoordinate? _pendingMove;

  @override
  PickedLocation? get initialLocation => widget.initialLocation;

  @override
  _MapPickerOptions get options => widget.options;

  @override
  void initState() {
    super.initState();
    initPicker();
    _initialCenter = BaatoCoordinate(latitude: selectedLat, longitude: selectedLng);
  }

  @override
  Future<void> moveCamera(double latitude, double longitude) async {
    final target = BaatoCoordinate(latitude: latitude, longitude: longitude);
    final controller = _mapController;
    if (controller == null) {
      // GPS answered before the map finished loading — fly there once it has.
      _pendingMove = target;
      return;
    }
    // No "moving" flag here: Baato has no camera-move callback for gesture
    // pans, and a move to the current centre may never fire idle.
    await controller.cameraManager?.moveTo(target, zoom: 17);
  }

  void _onMapCreated(BaatoMapController controller) {
    _mapController = controller;
    final pending = _pendingMove;
    _pendingMove = null;
    if (pending != null) moveCamera(pending.latitude, pending.longitude);
  }

  @override
  Future<String?> reverseGeocode(double latitude, double longitude) async {
    try {
      final response = await Baato.api.place.reverseGeocode(
        BaatoCoordinate(latitude: latitude, longitude: longitude),
      );
      final data = response.data;
      final place = (data != null && data.isNotEmpty) ? data.first : null;
      if (place != null) {
        return place.address.isNotEmpty ? place.address : place.name;
      }
    } catch (_) {
      // Fall through to the device geocoder below.
    }
    return _deviceReverseGeocode(latitude, longitude);
  }

  void _onCameraIdle() {
    final target = _mapController?.rawController?.cameraPosition?.target;
    if (target == null) return;
    onSettled(target.latitude, target.longitude);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(options.title), actions: appBarActions()),
      body: Stack(
        children: [
          BaatoMap(
            initialPosition: _initialCenter,
            initialZoom: 16,
            cameraTargetBounds: CameraTargetBounds(_bounds),
            myLocationEnabled: true,
            trackCameraPosition: true,
            onMapCreated: _onMapCreated,
            onCameraIdle: _onCameraIdle,
            onMapClick: (_, coordinate) =>
                moveCamera(coordinate.latitude, coordinate.longitude),
          ),
          centerPin(),
          if (!options.fineTune)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                child: BaatoPlaceAutoSuggestion(
                  hintText: 'Search in Kathmandu, Nepal',
                  currentCoordinate: BaatoCoordinate(
                    latitude: selectedLat,
                    longitude: selectedLng,
                  ),
                  onPlaceSelected: (_) {},
                  onPlaceDetailsRetrieved: (place) {
                    goTo(
                      place.centroid.latitude,
                      place.centroid.longitude,
                      label: place.address.isNotEmpty ? place.address : place.name,
                    );
                  },
                  inputDecoration: InputDecoration(
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
          bottomCard(),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Galli
// ---------------------------------------------------------------------------

Future<PickedLocation?> _pickWithGalli(
  BuildContext context,
  PickedLocation? initialLocation,
  _MapPickerOptions options,
) async {
  final initial = initialLocation != null &&
          NepalGeo.isWithinKathmanduValley(
            initialLocation.latitude,
            initialLocation.longitude,
          )
      ? LatLng(initialLocation.latitude, initialLocation.longitude)
      : LatLng(NepalGeo.defaultMapCenter.$1, NepalGeo.defaultMapCenter.$2);

  while (true) {
    if (!context.mounted) return null;
    // Galli's picker already uses a fixed centre pin over a draggable map,
    // with search and a my-location button.
    final picked = await galli.GalliLocationPicker.pickLocation(
      context,
      initialCoordinates: initial,
      useGalliBrand: false,
    );
    if (picked == null) return null;
    if (NepalGeo.isWithinKathmanduValley(picked.latitude, picked.longitude)) {
      if (!context.mounted) return null;
      final refusal = await locationLegRefusal(
        context,
        options.leg,
        placeNodeId: options.fineTune ? initialLocation?.placeNodeId : null,
        latitude: picked.latitude,
        longitude: picked.longitude,
      );
      if (refusal != null) {
        if (!context.mounted) return null;
        if (!await _askTryAgain(context, 'Location not available', refusal)) return null;
        continue;
      }
      if (options.fineTune && initialLocation != null) {
        return initialLocation.copyWith(
          latitude: picked.latitude,
          longitude: picked.longitude,
        );
      }
      var landmark = LandmarkValue(
        text: initialLocation?.landmark ?? '',
        id: initialLocation?.landmarkId,
      );
      if (options.askLandmark) {
        if (!context.mounted) return null;
        final chosen = await showLandmarkDialog(
          context,
          leg: options.leg,
          initial: landmark,
          latitude: picked.latitude,
          longitude: picked.longitude,
          isRequired: options.landmarkRequired,
        );
        if (chosen == null) continue;
        landmark = chosen;
      }
      return PickedLocation(
        latitude: picked.latitude,
        longitude: picked.longitude,
        name: picked.name,
        address: picked.address,
        landmark: landmark.isEmpty ? null : landmark.text.trim(),
        landmarkId: landmark.isEmpty ? null : landmark.id,
      );
    }
    if (!context.mounted) return null;
    if (!await _askTryAgain(context, 'Outside the delivery area', _outOfAreaMessage)) {
      return null;
    }
  }
}

/// "Cancel" / "Try again" dialog; true for try again.
Future<bool> _askTryAgain(BuildContext context, String title, String message) async {
  final tryAgain = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Try again'),
        ),
      ],
    ),
  );
  return tryAgain == true;
}

/// Asks for the nearest landmark around a point or place. Null when dismissed.
Future<LandmarkValue?> showLandmarkDialog(
  BuildContext context, {
  LandmarkValue initial = LandmarkValue.empty,
  LocationLeg? leg,
  String? nodeId,
  double? latitude,
  double? longitude,
  bool isRequired = false,
}) {
  var value = initial;
  return showDialog<LandmarkValue>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Nearest landmark'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: LandmarkField(
              dense: true,
              leg: leg,
              value: value,
              nodeId: nodeId,
              latitude: latitude,
              longitude: longitude,
              isRequired: isRequired,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
        actions: [
          if (!isRequired)
            TextButton(
              onPressed: () => Navigator.of(context).pop(LandmarkValue.empty),
              child: const Text('Skip'),
            ),
          FilledButton(
            onPressed: isRequired && value.isEmpty
                ? null
                : () => Navigator.of(context).pop(value),
            child: const Text('Continue'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Manual entry (type the address, GPS marks the spot)
// ---------------------------------------------------------------------------

class _ManualLocationPage extends StatefulWidget {
  const _ManualLocationPage({this.initialLocation, required this.options});

  final PickedLocation? initialLocation;
  final _MapPickerOptions options;

  @override
  State<_ManualLocationPage> createState() => _ManualLocationPageState();
}

class _ManualLocationPageState extends State<_ManualLocationPage> {
  final _addressController = TextEditingController();
  ({double lat, double lng})? _point;
  LandmarkValue _landmark = LandmarkValue.empty;
  bool _locating = false;
  bool _confirming = false;
  String? _legWarning;
  int _legSeq = 0;

  _MapPickerOptions get _options => widget.options;

  bool get _insideArea {
    final p = _point;
    return p != null && NepalGeo.isWithinKathmanduValley(p.lat, p.lng);
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialLocation;
    if (initial != null) {
      _addressController.text = initial.address ?? initial.name ?? '';
      _landmark = LandmarkValue(text: initial.landmark ?? '', id: initial.landmarkId);
      if (NepalGeo.isWithinKathmanduValley(initial.latitude, initial.longitude)) {
        _point = (lat: initial.latitude, lng: initial.longitude);
        unawaited(_refreshLegCheck());
      }
    }
    if (_point == null) unawaited(_useCurrentLocation());
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _refreshLegCheck() async {
    final p = _point;
    if (_options.leg == null || p == null || !_insideArea) return;
    final seq = ++_legSeq;
    final reason = await locationLegRefusal(context, _options.leg, latitude: p.lat, longitude: p.lng);
    if (!mounted || seq != _legSeq) return;
    setState(() => _legWarning = reason);
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final position = await _currentPosition();
      if (!mounted) return;
      if (position == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not get your location. Turn on location and try again.')),
        );
        return;
      }
      setState(() {
        _point = (lat: position.latitude, lng: position.longitude);
        _legWarning = null;
      });
      if (!_insideArea) return;
      unawaited(_refreshLegCheck());
      if (_addressController.text.trim().isEmpty) {
        final resolved = await _deviceReverseGeocode(position.latitude, position.longitude);
        if (mounted && resolved != null && _addressController.text.trim().isEmpty) {
          setState(() => _addressController.text = resolved);
        }
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _confirm() async {
    final p = _point;
    final address = _addressController.text.trim();
    String? problem;
    if (address.isEmpty) {
      problem = 'Type the address.';
    } else if (p == null) {
      problem = 'Tap "Use my current location" to mark the spot.';
    } else if (!_insideArea) {
      problem = _outOfAreaMessage;
    } else if (_options.askLandmark && _options.landmarkRequired && _landmark.isEmpty) {
      problem = 'Enter the nearest landmark.';
    }
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    setState(() => _confirming = true);
    final reason = await locationLegRefusal(
      context,
      _options.leg,
      landmarkId: _options.askLandmark ? _landmark.id : null,
      latitude: p!.lat,
      longitude: p.lng,
    );
    if (!mounted) return;
    setState(() {
      _confirming = false;
      _legWarning = reason;
    });
    if (reason != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
      return;
    }
    final landmark = _landmark.text.trim();
    Navigator.of(context).pop(
      PickedLocation(
        latitude: p.lat,
        longitude: p.lng,
        name: address,
        address: address,
        landmark: _options.askLandmark && landmark.isNotEmpty ? landmark : null,
        landmarkId: _options.askLandmark && landmark.isNotEmpty ? _landmark.id : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _point;
    return Scaffold(
      appBar: AppBar(title: const Text('Enter address')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            TextField(
              controller: _addressController,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Address',
                hintText: 'House / street, tole, area',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _locating ? null : _useCurrentLocation,
              icon: _locating
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.locateFixed, size: 16),
              label: Text(p == null ? 'Use my current location' : 'Update my current location'),
            ),
            const SizedBox(height: 6),
            if (p == null)
              Text(
                'Your GPS position marks the exact spot for the rider.',
                style: TextStyle(color: context.colors.textMuted, fontSize: 12.5),
              )
            else if (!_insideArea)
              const Text(_outOfAreaMessage, style: TextStyle(color: AppColors.danger, fontSize: 12.5))
            else ...[
              Text(
                'Location captured (${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)})',
                style: TextStyle(color: context.colors.textMuted, fontSize: 12.5),
              ),
              if (_legWarning != null) ...[
                const SizedBox(height: 4),
                Text(_legWarning!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
              ],
            ],
            if (_options.askLandmark) ...[
              const SizedBox(height: 16),
              LandmarkField(
                leg: _options.leg,
                value: _landmark,
                latitude: p?.lat,
                longitude: p?.lng,
                isRequired: _options.landmarkRequired,
                onChanged: (v) => setState(() => _landmark = v),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _confirming || _legWarning != null ? null : _confirm,
              child: _confirming
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Use this address'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// OpenStreetMap (last-resort, uncapped fallback)
// ---------------------------------------------------------------------------

// The standard OSM tile server is meant for low-volume use; it's only ever
// reached here once both paid providers' monthly quotas are exhausted.
const _osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

class _OsmStaticPreview extends StatelessWidget {
  const _OsmStaticPreview({required this.location});

  final PickedLocation location;

  @override
  Widget build(BuildContext context) {
    final point = ll.LatLng(location.latitude, location.longitude);
    return IgnorePointer(
      child: FlutterMap(
        options: MapOptions(initialCenter: point, initialZoom: 15),
        children: [
          TileLayer(urlTemplate: _osmTileUrl, userAgentPackageName: 'com.godokan.godelivery'),
          MarkerLayer(markers: [
            Marker(
              point: point,
              width: 32,
              height: 32,
              child: Icon(LucideIcons.mapPin, color: AppColors.primary, size: 32),
            ),
          ]),
        ],
      ),
    );
  }
}

class _OsmLocationPickerPage extends StatefulWidget {
  const _OsmLocationPickerPage({this.initialLocation, required this.options});

  final PickedLocation? initialLocation;
  final _MapPickerOptions options;

  @override
  State<_OsmLocationPickerPage> createState() => _OsmLocationPickerPageState();
}

class _OsmLocationPickerPageState
    extends _CenterPinPickerState<_OsmLocationPickerPage> {
  static final _bounds = LatLngBounds(
    ll.LatLng(NepalGeo.minLatitude, NepalGeo.minLongitude),
    ll.LatLng(NepalGeo.maxLatitude, NepalGeo.maxLongitude),
  );

  final _mapController = MapController();
  final _searchController = TextEditingController();
  late final ll.LatLng _initialCenter;
  bool _searching = false;
  List<PhotonResult> _suggestions = const [];
  Timer? _suggestionDebounce;
  Timer? _settleDebounce;

  @override
  PickedLocation? get initialLocation => widget.initialLocation;

  @override
  _MapPickerOptions get options => widget.options;

  @override
  void initState() {
    super.initState();
    initPicker();
    _initialCenter = ll.LatLng(selectedLat, selectedLng);
  }

  @override
  void dispose() {
    _suggestionDebounce?.cancel();
    _settleDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Future<void> moveCamera(double latitude, double longitude) async {
    try {
      _mapController.move(ll.LatLng(latitude, longitude), 17);
    } catch (_) {
      // Map not rendered yet — retry on the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(ll.LatLng(latitude, longitude), 17);
        } catch (_) {}
      });
    }
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    onMoveStarted();
    _settleDebounce?.cancel();
    _settleDebounce = Timer(const Duration(milliseconds: 450), () {
      onSettled(camera.center.latitude, camera.center.longitude);
    });
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _searching) return;
    setState(() => _searching = true);
    try {
      final results = await PhotonSearch.search(query);
      if (results.isEmpty) throw const FormatException();
      final first = results.first;
      await goTo(first.latitude, first.longitude, label: first.label);
      if (mounted) setState(() => _suggestions = const []);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location not found. Try a larger area or city name.')),
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _onSearchChanged(String value) {
    _suggestionDebounce?.cancel();
    final query = value.trim();
    if (query.length < 2) {
      setState(() => _suggestions = const []);
      return;
    }
    _suggestionDebounce = Timer(const Duration(milliseconds: 450), () async {
      final results = await PhotonSearch.search(query);
      if (!mounted || _searchController.text.trim() != query) return;
      setState(() => _suggestions = results);
    });
  }

  Future<void> _chooseSuggestion(PhotonResult suggestion) async {
    FocusScope.of(context).unfocus();
    _searchController.text = suggestion.label;
    setState(() => _suggestions = const []);
    await goTo(suggestion.latitude, suggestion.longitude, label: suggestion.label);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(options.title), actions: appBarActions()),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: 16,
              cameraConstraint: CameraConstraint.containCenter(bounds: _bounds),
              onTap: (_, point) => moveCamera(point.latitude, point.longitude),
              onPositionChanged: _onPositionChanged,
            ),
            children: [
              TileLayer(
                urlTemplate: _osmTileUrl,
                userAgentPackageName: 'com.godokan.godelivery',
              ),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
          centerPin(),
          if (!options.fineTune)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onChanged: _onSearchChanged,
                      onSubmitted: (_) => _search(),
                      decoration: InputDecoration(
                        hintText: 'Search in Kathmandu, Nepal',
                        prefixIcon: const Icon(LucideIcons.search, size: 19),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : IconButton(
                                onPressed: _search,
                                icon: const Icon(LucideIcons.arrowRight, size: 19),
                              ),
                        filled: true,
                        fillColor: Theme.of(context).colorScheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (_suggestions.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: _suggestions.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final suggestion = _suggestions[index];
                            return Material(
                              color: Colors.transparent,
                              child: ListTile(
                                dense: true,
                                leading: const Icon(LucideIcons.mapPin, size: 18),
                                title: Text(
                                  suggestion.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => _chooseSuggestion(suggestion),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          bottomCard(),
        ],
      ),
    );
  }
}
