import 'campaign.dart';

enum AuthSessionStatus { login, signupRequired }

/// The `user` block of an AuthSession / session response.
class AuthSessionUser {
  const AuthSessionUser({
    required this.id,
    required this.role,
    this.name,
    this.phoneNumber,
    this.email,
    this.status,
  });

  factory AuthSessionUser.fromJson(Map<String, dynamic> json) {
    return AuthSessionUser(
      id: json['id'] as String,
      role: json['role'] as String? ?? 'CUSTOMER',
      name: json['name'] as String?,
      phoneNumber: json['phoneNumber'] as String?,
      email: json['email'] as String?,
      status: json['status'] as String?,
    );
  }

  final String id;

  /// Raw API role: `CUSTOMER`, `RIDER` or `ADMIN`.
  final String role;
  final String? name;
  final String? phoneNumber;
  final String? email;
  final String? status;
}

/// Returned by `POST /auth/otp/verify` and `POST /auth/sign-in/password`.
/// Both statuses carry a session token; a SIGNUP_REQUIRED token only works
/// for /auth/session, /auth/signup/complete and /auth/logout.
class AuthSession {
  const AuthSession({
    required this.status,
    required this.token,
    required this.user,
    this.expiresAt,
    this.reactivated = false,
    this.mustSetPassword = false,
    this.campaign,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      status: json['status'] == 'LOGIN'
          ? AuthSessionStatus.login
          : AuthSessionStatus.signupRequired,
      token: json['token'] as String,
      expiresAt: json['expiresAt'] == null
          ? null
          : DateTime.tryParse(json['expiresAt'] as String),
      reactivated: json['reactivated'] == true,
      mustSetPassword: json['mustSetPassword'] == true,
      user: AuthSessionUser.fromJson(json['user'] as Map<String, dynamic>),
      campaign: json['campaign'] is Map<String, dynamic>
          ? CampaignJoinResult.fromJson(
              json['campaign'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  /// Outcome of the campaign code sent with the sign-in (or of an offer
  /// applied automatically), when there was one.
  final CampaignJoinResult? campaign;

  final AuthSessionStatus status;
  final String token;
  final DateTime? expiresAt;
  final bool reactivated;

  /// Signed in with a code and the account has no password yet: show
  /// "Set your password" (`POST /auth/password/set`) before the app.
  final bool mustSetPassword;
  final AuthSessionUser user;
}

enum IdentifyNext { password, otpSent, signup, noChannel }

/// `POST /auth/identify`: what the identifier-first sign-in shows next.
class IdentifyResult {
  const IdentifyResult({
    required this.next,
    required this.identifierIsEmail,
    required this.smsEnabled,
    this.channel,
    this.destination,
    this.phoneNumber,
    this.email,
    this.message,
  });

  factory IdentifyResult.fromJson(Map<String, dynamic> json) {
    final next = (json['next'] as String? ?? '').toUpperCase();
    return IdentifyResult(
      next: switch (next) {
        'PASSWORD' => IdentifyNext.password,
        'OTP_SENT' => IdentifyNext.otpSent,
        'SIGNUP' => IdentifyNext.signup,
        _ => IdentifyNext.noChannel,
      },
      identifierIsEmail:
          (json['identifierType'] as String? ?? '').toUpperCase() == 'EMAIL',
      smsEnabled: json['smsEnabled'] == true,
      channel: (json['channel'] as String?)?.toUpperCase(),
      destination: json['destination'] as String?,
      phoneNumber: json['phoneNumber'] as String?,
      email: json['email'] as String?,
      message: json['message'] as String?,
    );
  }

  final IdentifyNext next;
  final bool identifierIsEmail;
  final bool smsEnabled;

  /// `EMAIL` or `SMS`, when a code was sent.
  final String? channel;

  /// Masked address the code went to, e.g. `a***@gmail.com`.
  final String? destination;
  final String? phoneNumber;
  final String? email;
  final String? message;
}

/// `POST /auth/signup/start`.
class CodeSentResult {
  const CodeSentResult({required this.channel, required this.destination});

  factory CodeSentResult.fromJson(Map<String, dynamic> json) => CodeSentResult(
    channel: (json['channel'] as String? ?? '').toUpperCase(),
    destination: json['destination'] as String? ?? '',
  );

  final String channel;
  final String destination;
}

/// `GET /auth/session`.
class SessionInfo {
  const SessionInfo({
    required this.user,
    required this.signupRequired,
    required this.hasPassword,
    this.sessionId,
    this.expiresAt,
  });

  factory SessionInfo.fromJson(Map<String, dynamic> json) {
    final session = json['session'] as Map<String, dynamic>?;
    final expiresAt = session?['expiresAt'];
    return SessionInfo(
      user: AuthSessionUser.fromJson(json['user'] as Map<String, dynamic>),
      signupRequired: json['signupRequired'] == true,
      hasPassword: json['hasPassword'] == true,
      sessionId: session?['id'] as String?,
      expiresAt: expiresAt is String ? DateTime.tryParse(expiresAt) : null,
    );
  }

  final AuthSessionUser user;
  final bool signupRequired;
  final bool hasPassword;
  final String? sessionId;
  final DateTime? expiresAt;
}
