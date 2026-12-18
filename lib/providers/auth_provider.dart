import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/session_events.dart';
import '../core/storage/token_storage.dart';
import '../core/links/pending_campaign.dart';
import '../data/auth_repository.dart';
import '../models/campaign.dart';
import '../data/user_repository.dart';
import '../models/auth.dart';
import '../models/location.dart';
import '../models/user.dart';

enum AuthStatus { loading, unauthenticated, signupRequired, authenticated }

class AuthState {
  const AuthState._(this.status, this.user, {this.mustSetPassword = false});

  const AuthState.loading() : this._(AuthStatus.loading, null);
  const AuthState.unauthenticated() : this._(AuthStatus.unauthenticated, null);

  /// Signed in with a session token, but the account must finish signup
  /// (name, shop, password) before anything else works.
  const AuthState.signupRequired() : this._(AuthStatus.signupRequired, null);
  const AuthState.authenticated(AppUser user, {bool mustSetPassword = false})
    : this._(AuthStatus.authenticated, user, mustSetPassword: mustSetPassword);

  final AuthStatus status;
  final AppUser? user;

  /// Signed in with a code on an account without a password: the router
  /// keeps the user on /sign-in/set-password until one is set.
  final bool mustSetPassword;

  bool get isLoading => status == AuthStatus.loading;
  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isSignupRequired => status == AuthStatus.signupRequired;
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// `GET /auth/session` for the signed-in user; settings use [SessionInfo.hasPassword]
/// to pick between "Set password" and "Change password".
final sessionInfoProvider = FutureProvider.autoDispose<SessionInfo>((ref) {
  return ref.watch(authRepositoryProvider).getSession();
});

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final events = ref.watch(sessionEventsProvider);
    events.onSessionExpired = () {
      state = const AuthState.unauthenticated();
    };
    events.onSignupRequired = () {
      if (!state.isSignupRequired) state = const AuthState.signupRequired();
    };
    ref.onDispose(() {
      events.onSessionExpired = null;
      events.onSignupRequired = null;
    });

    _bootstrap();
    return const AuthState.loading();
  }

  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> _bootstrap() async {
    try {
      // Old JWT keys are never read; dropping them signs upgraded users out once.
      await _storage.clearLegacy().catchError((_) {});
      final session = await _storage.read();
      if (session == null) {
        state = const AuthState.unauthenticated();
        return;
      }
      final info = await _repo.getSession();
      if (info.signupRequired) {
        state = const AuthState.signupRequired();
        return;
      }
      final user = await ref.read(userRepositoryProvider).getMe();
      state = AuthState.authenticated(user);
    } catch (e) {
      // A 401 already cleared the stored session in the dio interceptor.
      // Other failures (offline, server down) keep the token so the next
      // launch can retry.
      if (e is ApiException && e.statusCode == 401) {
        await _storage.clear().catchError((_) {});
      }
      state = const AuthState.unauthenticated();
    }
  }

  Future<void> requestOtp(String phoneNumber) {
    return _repo.requestOtp(phoneNumber);
  }

  Future<AuthSession> verifyOtp({
    required String phoneNumber,
    required String code,
  }) async {
    final session = await _repo.verifyOtp(
      phoneNumber: phoneNumber,
      code: code,
      campaignCode: _pendingCode,
    );
    await _applySession(session);
    await _handleCampaign(session.campaign);
    return session;
  }

  /// Code from `POST /auth/identify` (OTP_SENT).
  Future<AuthSession> identifyVerify({
    required String identifier,
    required String code,
  }) async {
    final session = await _repo.identifyVerify(
      identifier: identifier,
      code: code,
      campaignCode: _pendingCode,
    );
    await _applySession(session);
    await _handleCampaign(session.campaign);
    return session;
  }

  /// Signup code; the SIGNUP_REQUIRED session routes to the details page.
  Future<AuthSession> signupVerify({
    required String phoneNumber,
    String? email,
    required String code,
  }) async {
    final session = await _repo.signupVerify(
      phoneNumber: phoneNumber,
      email: email,
      code: code,
      campaignCode: _pendingCode,
    );
    await _applySession(session);
    await _handleCampaign(session.campaign);
    return session;
  }

  /// Sets the first password after a code sign-in, then lets the router in.
  Future<void> setInitialPassword(String newPassword, {String? email}) async {
    await _repo.setPassword(newPassword, email: email);
    // Re-read the profile when an email was added, so it shows everywhere.
    final user = (email != null && email.trim().isNotEmpty) || state.user == null
        ? await ref.read(userRepositoryProvider).getMe()
        : state.user!;
    state = AuthState.authenticated(user);
  }

  /// Pass exactly one of [phoneNumber] or [email].
  Future<AuthSession> signInWithPassword({
    String? phoneNumber,
    String? email,
    required String password,
  }) async {
    final session = await _repo.signInWithPassword(
      phoneNumber: phoneNumber,
      email: email,
      password: password,
      campaignCode: _pendingCode,
    );
    await _applySession(session);
    await _handleCampaign(session.campaign);
    return session;
  }

  Future<void> completeSignup({
    required String name,
    required String shopName,
    required LocationInput shopLocation,
    required String password,
    String? email,
  }) async {
    final campaign = await _repo.completeSignup(
      name: name,
      shopName: shopName,
      shopLocation: shopLocation,
      password: password,
      email: email,
      campaignCode: _pendingCode,
    );
    await _handleCampaign(campaign);
    // Same session token stays valid; it now has full access.
    final user = await ref.read(userRepositoryProvider).getMe();
    state = AuthState.authenticated(user);
  }

  /// Code from a link (godelivery.com.np/login?campaign=…), sent with sign-in.
  String? get _pendingCode => ref.read(pendingCampaignProvider);

  /// Tells the user what happened to the offer. A code waiting for signup
  /// to finish (PENDING_SIGNUP) is kept and sent again with completeSignup.
  Future<void> _handleCampaign(CampaignJoinResult? result) async {
    if (result == null) return;
    if (result.status != 'PENDING_SIGNUP') {
      await ref.read(pendingCampaignProvider.notifier).clear();
    }
    if (result.message.isNotEmpty) showAppMessage(result.message);
  }

  Future<void> refreshMe() async {
    try {
      final user = await ref.read(userRepositoryProvider).getMe();
      state = AuthState.authenticated(
        user,
        mustSetPassword: state.mustSetPassword,
      );
    } catch (_) {
      // Keep the current state; a transient failure shouldn't sign anyone out.
    }
  }

  Future<void> logout({bool allDevices = false}) async {
    try {
      await _repo.logout(allDevices: allDevices);
    } catch (_) {
      // Best-effort server-side revoke; still clear the local session below.
    }
    await _storage.clear();
    state = const AuthState.unauthenticated();
  }

  Future<void> _applySession(AuthSession session) async {
    await _storage.save(
      StoredSession(
        token: session.token,
        expiresAt: session.expiresAt,
        userId: session.user.id,
        role: session.user.role,
      ),
    );
    if (session.status == AuthSessionStatus.signupRequired) {
      state = const AuthState.signupRequired();
      return;
    }
    final user = await ref.read(userRepositoryProvider).getMe();
    state = AuthState.authenticated(
      user,
      mustSetPassword: session.mustSetPassword,
    );
  }
}
