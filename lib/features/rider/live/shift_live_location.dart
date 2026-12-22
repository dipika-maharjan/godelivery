import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../data/rider_self_repository.dart';
import '../../../providers/auth_provider.dart';

/// Shift-wide live location ("I'm on duty — admins can see me"), separate
/// from per-order sharing in `liveLocationSharingProvider`. While on, the
/// app pings `POST /riders/me/location` (no order id) every ~20 s while it
/// is in the foreground.
final shiftLiveLocationProvider =
    NotifierProvider<ShiftLiveLocationController, ShiftLiveLocationState>(
      ShiftLiveLocationController.new,
    );

class ShiftLiveLocationState {
  const ShiftLiveLocationState({
    this.on = false,
    this.busy = false,
    this.restored = false,
    this.lastPingAt,
  });

  final bool on;
  final bool busy;

  /// Whether the switch has been synced from `GET /riders/me` yet.
  final bool restored;
  final DateTime? lastPingAt;

  ShiftLiveLocationState copyWith({
    bool? on,
    bool? busy,
    bool? restored,
    DateTime? lastPingAt,
  }) => ShiftLiveLocationState(
    on: on ?? this.on,
    busy: busy ?? this.busy,
    restored: restored ?? this.restored,
    lastPingAt: lastPingAt ?? this.lastPingAt,
  );
}

class ShiftLiveLocationController extends Notifier<ShiftLiveLocationState> {
  static const _interval = Duration(seconds: 20);

  Timer? _timer;
  bool _pinging = false;

  @override
  ShiftLiveLocationState build() {
    ref.listen(authControllerProvider, (_, next) {
      if (!next.isAuthenticated) {
        _stopTimer();
        state = const ShiftLiveLocationState();
      }
    });
    ref.onDispose(_stopTimer);
    return const ShiftLiveLocationState();
  }

  /// Syncs the switch with the server (call once the rider UI is up). If the
  /// server says it's on, resumes pinging.
  Future<void> restore() async {
    if (state.restored) return;
    try {
      final me = await ref.read(riderSelfRepositoryProvider).me();
      state = state.copyWith(on: me.liveLocationOn, restored: true);
      if (me.liveLocationOn) {
        if (await _ensurePermission() == null) {
          _startTimer();
        }
      }
    } catch (_) {
      // Leave it off; the rider can switch it on manually.
    }
  }

  /// Re-reads `liveLocationOn` from the server and follows it. The backend
  /// switches it on whenever an admin assigns this rider or approves their
  /// claim, so this is called after assignment pushes / when the assigned
  /// list gains a job — pinging then starts without the rider touching the
  /// toggle (prompting for location permission if it hasn't been given).
  Future<void> resync() async {
    try {
      final me = await ref.read(riderSelfRepositoryProvider).me();
      state = state.copyWith(on: me.liveLocationOn, restored: true);
      if (!me.liveLocationOn) {
        _stopTimer();
      } else if (_timer == null && await _ensurePermission() == null) {
        _startTimer();
      }
    } catch (_) {
      // Keep the current state; the next push or resume tries again.
    }
  }

  /// Returns an error message to show, or null on success.
  Future<String?> setOn(bool on) async {
    if (state.busy) return null;
    if (on) {
      final error = await _ensurePermission();
      if (error != null) return error;
    }
    state = state.copyWith(busy: true);
    try {
      final me = await ref.read(riderSelfRepositoryProvider).setLiveLocation(on);
      state = state.copyWith(on: me.liveLocationOn, busy: false, restored: true);
      if (me.liveLocationOn) {
        _startTimer();
      } else {
        _stopTimer();
      }
      return null;
    } catch (e) {
      state = state.copyWith(busy: false);
      return 'Could not update live location. Please try again.';
    }
  }

  Future<String?> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Turn on location services first.';
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      return 'Location permission is needed for live location.';
    }
    if (permission == LocationPermission.deniedForever) {
      return 'Location permission is blocked — enable it in Settings.';
    }
    return null;
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_interval, (_) => _ping());
    _ping();
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _ping() async {
    if (_pinging) return;
    _pinging = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      await ref.read(riderSelfRepositoryProvider).ping(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        speedKmh: position.speed >= 0 ? position.speed * 3.6 : null,
        heading: position.heading >= 0 ? position.heading : null,
      );
      state = state.copyWith(lastPingAt: DateTime.now());
    } catch (_) {
      // A missed ping is retried on the next tick.
    } finally {
      _pinging = false;
    }
  }
}
