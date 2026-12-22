import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../core/network/api_exception.dart';
import '../data/riders_repository.dart';
import '../models/rider.dart';
import 'auth_provider.dart';

/// Why [RiderAvailabilityController.ensureLocationReady] refused.
enum RiderLocationProblem { servicesOff, permissionDenied, permissionBlocked }

class RiderAvailabilityState {
  const RiderAvailabilityState({
    this.rider,
    this.loading = false,
    this.acting = false,
    this.notice,
    this.noticeId = 0,
  });

  final Rider? rider;
  final bool loading;
  final bool acting;

  /// Something the rider should be told that didn't come from a tap — e.g.
  /// they were taken offline because location got switched off. [noticeId]
  /// changes with every new notice so listeners can show each one once.
  final String? notice;
  final int noticeId;

  /// Online and open to new jobs. Unknown (not loaded yet) counts as
  /// offline — the API refuses claims from offline riders anyway.
  bool get isOnline => rider?.isAvailable ?? false;

  RiderAvailabilityState copyWith({
    Rider? rider,
    bool? loading,
    bool? acting,
  }) => RiderAvailabilityState(
    rider: rider ?? this.rider,
    loading: loading ?? this.loading,
    acting: acting ?? this.acting,
    notice: notice,
    noticeId: noticeId,
  );

  RiderAvailabilityState withNotice(String message) => RiderAvailabilityState(
    rider: rider,
    loading: loading,
    acting: acting,
    notice: message,
    noticeId: noticeId + 1,
  );
}

/// The signed-in rider's online/offline switch, shared by the availability
/// card and the job list (claim buttons are disabled while offline).
///
/// A rider can only be online with phone location on: going online sends
/// the current GPS fix (the API requires it), and while online this watches
/// the location service — if it's switched off, or permission is revoked
/// (checked on resume), the rider is set offline and told why.
final riderAvailabilityProvider =
    NotifierProvider<RiderAvailabilityController, RiderAvailabilityState>(
      RiderAvailabilityController.new,
    );

class RiderAvailabilityController extends Notifier<RiderAvailabilityState> {
  static const _locationOffNotice =
      "Location was turned off, so you're now offline. "
      'Turn location back on to go online again.';

  StreamSubscription<ServiceStatus>? _serviceStatusSub;
  AppLifecycleListener? _lifecycleListener;

  @override
  RiderAvailabilityState build() {
    ref.listen(authControllerProvider, (_, next) {
      if (!next.isAuthenticated) state = const RiderAvailabilityState();
    });
    if (!kIsWeb) {
      _serviceStatusSub = Geolocator.getServiceStatusStream().listen((status) {
        if (status == ServiceStatus.disabled) {
          _goOfflineForLocation();
        }
      }, onError: (_) {});
    }
    _lifecycleListener = AppLifecycleListener(onResume: _checkLocationStillOn);
    ref.onDispose(() {
      _serviceStatusSub?.cancel();
      _lifecycleListener?.dispose();
    });
    return const RiderAvailabilityState();
  }

  /// Fetches the rider's current status from `GET /riders/me`.
  Future<void> load() async {
    if (state.loading) return;
    state = state.copyWith(loading: state.rider == null);
    try {
      final rider = await ref.read(ridersRepositoryProvider).getMe();
      state = state.copyWith(rider: rider, loading: false);
      await _checkLocationStillOn();
    } catch (_) {
      state = state.copyWith(loading: false);
    }
  }

  /// Checks location services and permission (prompting for permission if
  /// it hasn't been asked yet). Null when the rider can go online.
  Future<RiderLocationProblem?> ensureLocationReady() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return RiderLocationProblem.servicesOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return RiderLocationProblem.permissionBlocked;
    }
    if (permission == LocationPermission.denied) {
      return RiderLocationProblem.permissionDenied;
    }
    return null;
  }

  /// Goes online with the phone's current position. Call only after
  /// [ensureLocationReady] returned null. Returns an error message to show,
  /// or null once the rider is online.
  Future<String?> goOnline() async {
    if (state.acting) return null;
    state = state.copyWith(acting: true);
    try {
      final Position position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 20),
          ),
        );
      } catch (_) {
        return "Couldn't get your location. Make sure location is on and "
            'try again.';
      }
      final rider = await ref
          .read(ridersRepositoryProvider)
          .setAvailability(
            true,
            latitude: position.latitude,
            longitude: position.longitude,
            accuracyMeters: position.accuracy,
          );
      state = state.copyWith(rider: rider);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not update availability.';
    } finally {
      state = state.copyWith(acting: false);
    }
  }

  /// Returns an error message to show, or null once the rider is offline.
  Future<String?> goOffline() async {
    if (state.acting) return null;
    state = state.copyWith(acting: true);
    try {
      final rider = await ref
          .read(ridersRepositoryProvider)
          .setAvailability(false);
      state = state.copyWith(rider: rider);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not update availability.';
    } finally {
      state = state.copyWith(acting: false);
    }
  }

  Future<void> _checkLocationStillOn() async {
    if (!state.isOnline || state.acting) return;
    final permission = await Geolocator.checkPermission();
    if (!await Geolocator.isLocationServiceEnabled() ||
        permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      await _goOfflineForLocation();
    }
  }

  Future<void> _goOfflineForLocation() async {
    if (!state.isOnline) return;
    final error = await goOffline();
    // On failure the next resume or service-status event retries.
    if (error == null) state = state.withNotice(_locationOffNotice);
  }
}
