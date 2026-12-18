import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'session_events.dart';

/// Auth calls where a 401 means "wrong credentials / code", not "your
/// session is gone", so they must not sign the user out.
const _credentialPaths = [
  '/auth/otp/',
  '/auth/sign-in/',
  '/auth/password/forgot',
  '/auth/password/reset',
  '/auth/password/change',
];

/// Builds the single shared [Dio] client used by every repository.
///
/// Attaches the stored session token as a bearer token. There is no refresh:
/// a 401 on a signed-in call means the session is invalid, expired or
/// revoked, so the stored session is cleared and
/// [SessionEvents.onSessionExpired] fires. A 403 `SIGNUP_REQUIRED` fires
/// [SessionEvents.onSignupRequired].
final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  final sessionEvents = ref.watch(sessionEventsProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: const {'Content-Type': 'application/json'},
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final session = await tokenStorage.read();
        if (session != null) {
          options.headers['Authorization'] = 'Bearer ${session.token}';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final status = error.response?.statusCode;
        final path = error.requestOptions.path;
        final sentToken = error.requestOptions.headers.containsKey(
          'Authorization',
        );
        final isCredentialCall = _credentialPaths.any(path.contains);

        if (status == 401 && sentToken && !isCredentialCall) {
          await tokenStorage.clear();
          sessionEvents.onSessionExpired?.call();
        } else if (status == 403) {
          final data = error.response?.data;
          if (data is Map && data['code'] == 'SIGNUP_REQUIRED') {
            sessionEvents.onSignupRequired?.call();
          }
        }
        handler.next(error);
      },
    ),
  );

  return dio;
});
