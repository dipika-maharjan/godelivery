import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/theme_storage.dart' show sharedPreferencesProvider;

/// A promo/campaign code that arrived through a link (e.g.
/// godelivery.com.np/login?campaign=FIRSTFREE or /campaigns/<slug>), kept
/// until the user signs in or finishes signing up, then sent as
/// `campaignCode` so the offer is applied in the app just like on the web.
/// Persisted for a day so it survives the app being killed mid-signup.
final pendingCampaignProvider =
    NotifierProvider<PendingCampaignController, String?>(
      PendingCampaignController.new,
    );

class PendingCampaignController extends Notifier<String?> {
  static const _codeKey = 'godelivery.pendingCampaign.code';
  static const _atKey = 'godelivery.pendingCampaign.at';
  static const _ttl = Duration(hours: 24);

  @override
  String? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final code = await prefs.getString(_codeKey);
    final at = await prefs.getInt(_atKey);
    if (code == null || at == null) return;
    final saved = DateTime.fromMillisecondsSinceEpoch(at);
    if (DateTime.now().difference(saved) > _ttl) {
      await clear();
      return;
    }
    state ??= code;
  }

  Future<void> set(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return;
    state = normalized;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_codeKey, normalized);
    await prefs.setInt(_atKey, DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> clear() async {
    state = null;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(_codeKey);
    await prefs.remove(_atKey);
  }
}

/// App-wide snackbars (campaign results after sign-in, link notices).
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

void showAppMessage(String message) {
  rootMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
