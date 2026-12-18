import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A tiny out-of-band hook so the network layer can tell the auth layer
/// "the session is dead" (401) or "this account must finish signup" (403
/// SIGNUP_REQUIRED) without importing it directly (avoids a
/// dio_client <-> auth_provider circular provider dependency).
class SessionEvents {
  VoidCallback? onSessionExpired;
  VoidCallback? onSignupRequired;
}

final sessionEventsProvider = Provider<SessionEvents>((ref) => SessionEvents());
