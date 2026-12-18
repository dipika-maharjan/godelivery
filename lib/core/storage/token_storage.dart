import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return TokenStorage(ref.watch(secureStorageProvider));
});

/// The signed-in session as kept on the device: the opaque session token
/// sent as `Authorization: Bearer <token>`, plus a little metadata from the
/// AuthSession response.
class StoredSession {
  const StoredSession({
    required this.token,
    this.expiresAt,
    this.userId,
    this.role,
  });

  final String token;
  final DateTime? expiresAt;
  final String? userId;

  /// Raw API role (`CUSTOMER` / `RIDER` / `ADMIN`).
  final String? role;
}

/// Wraps secure storage for the session token.
class TokenStorage {
  TokenStorage(this._storage);

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'godelivery.sessionToken';
  static const _expiresAtKey = 'godelivery.sessionExpiresAt';
  static const _userIdKey = 'godelivery.sessionUserId';
  static const _roleKey = 'godelivery.sessionRole';

  // Pre-session-auth JWT pair. Never read; deleted so users who upgrade are
  // signed out once and land on sign-in.
  static const _legacyKeys = [
    'godelivery.accessToken',
    'godelivery.refreshToken',
  ];

  Future<StoredSession?> read() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    final expiresAt = await _storage.read(key: _expiresAtKey);
    return StoredSession(
      token: token,
      expiresAt: expiresAt == null ? null : DateTime.tryParse(expiresAt),
      userId: await _storage.read(key: _userIdKey),
      role: await _storage.read(key: _roleKey),
    );
  }

  Future<void> save(StoredSession session) async {
    await _storage.write(key: _tokenKey, value: session.token);
    await _writeOrDelete(_expiresAtKey, session.expiresAt?.toIso8601String());
    await _writeOrDelete(_userIdKey, session.userId);
    await _writeOrDelete(_roleKey, session.role);
  }

  Future<void> clear() async {
    for (final key in [_tokenKey, _expiresAtKey, _userIdKey, _roleKey]) {
      await _storage.delete(key: key);
    }
    await clearLegacy();
  }

  /// Removes the old access/refresh token keys, if any.
  Future<void> clearLegacy() async {
    for (final key in _legacyKeys) {
      await _storage.delete(key: key);
    }
  }

  Future<void> _writeOrDelete(String key, String? value) async {
    if (value == null) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: value);
    }
  }
}
