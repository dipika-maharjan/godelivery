import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/auth.dart';
import '../models/location.dart';
import '../models/campaign.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(dioProvider));
});

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// `GET /auth/config`: whether SMS codes can be sent at all.
  Future<bool> smsEnabled() => _call(() async {
    final response = await _dio.get('/auth/config');
    return (response.data as Map<String, dynamic>)['smsEnabled'] == true;
  });

  /// Identifier-first sign-in: phone or email decides the next step.
  Future<IdentifyResult> identify(String identifier) => _call(() async {
    final response = await _dio.post(
      '/auth/identify',
      data: {'identifier': identifier},
    );
    return IdentifyResult.fromJson(response.data as Map<String, dynamic>);
  });

  /// Code sent by [identify] (OTP_SENT) for an account without a password.
  Future<AuthSession> identifyVerify({
    required String identifier,
    required String code,
    String? campaignCode,
  }) => _call(() async {
    final response = await _dio.post(
      '/auth/identify/verify',
      data: {
        'identifier': identifier,
        'code': code,
        'campaignCode': ?campaignCode,
      },
    );
    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  });

  /// Sends a signup code (by email while SMS is off, so [email] is needed).
  Future<CodeSentResult> signupStart({
    required String phoneNumber,
    String? email,
  }) => _call(() async {
    final response = await _dio.post(
      '/auth/signup/start',
      data: {
        'phoneNumber': phoneNumber,
        if (email != null && email.isNotEmpty) 'email': email,
      },
    );
    return CodeSentResult.fromJson(response.data as Map<String, dynamic>);
  });

  /// Returns a SIGNUP_REQUIRED session; finish with [completeSignup].
  Future<AuthSession> signupVerify({
    required String phoneNumber,
    String? email,
    required String code,
    String? campaignCode,
  }) => _call(() async {
    final response = await _dio.post(
      '/auth/signup/verify',
      data: {
        'phoneNumber': phoneNumber,
        if (email != null && email.isNotEmpty) 'email': email,
        'code': code,
        'campaignCode': ?campaignCode,
      },
    );
    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  });

  /// Sends a password-reset code to the account's email (or SMS).
  Future<void> forgotPasswordCode(String identifier) => _call(() async {
    await _dio.post(
      '/auth/password/forgot-code',
      data: {'identifier': identifier},
    );
  });

  Future<void> resetPasswordWithCode({
    required String identifier,
    required String code,
    required String newPassword,
  }) => _call(() async {
    await _dio.post(
      '/auth/password/reset-code',
      data: {
        'identifier': identifier,
        'code': code,
        'newPassword': newPassword,
      },
    );
  });

  Future<void> requestOtp(String phoneNumber) => _call(() async {
    await _dio.post('/auth/otp/request', data: {'phoneNumber': phoneNumber});
  });

  Future<AuthSession> verifyOtp({
    required String phoneNumber,
    required String code,
    String? campaignCode,
  }) => _call(() async {
    final response = await _dio.post(
      '/auth/otp/verify',
      data: {
        'phoneNumber': phoneNumber,
        'code': code,
        'campaignCode': ?campaignCode,
      },
    );
    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  });

  /// Pass exactly one of [phoneNumber] or [email].
  Future<AuthSession> signInWithPassword({
    String? phoneNumber,
    String? email,
    required String password,
    String? campaignCode,
  }) => _call(() async {
    final response = await _dio.post(
      '/auth/sign-in/password',
      data: {
        'phoneNumber': ?phoneNumber,
        'email': ?email,
        'password': password,
        'campaignCode': ?campaignCode,
      },
    );
    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  });

  /// Uses the stored (signup-required) session token. Returns the outcome
  /// of the campaign code / automatic offers, when there was one.
  Future<CampaignJoinResult?> completeSignup({
    required String name,
    required String shopName,
    required LocationInput shopLocation,
    required String password,
    String? email,
    String? campaignCode,
  }) => _call(() async {
    final response = await _dio.post(
      '/auth/signup/complete',
      data: {
        'name': name,
        'shopName': shopName,
        'shopLocation': shopLocation.toJson(),
        'password': password,
        if (email != null && email.isNotEmpty) 'email': email,
        'campaignCode': ?campaignCode,
      },
    );
    final campaign = (response.data as Map<String, dynamic>?)?['campaign'];
    return campaign is Map<String, dynamic>
        ? CampaignJoinResult.fromJson(campaign)
        : null;
  });

  Future<SessionInfo> getSession() => _call(() async {
    final response = await _dio.get('/auth/session');
    return SessionInfo.fromJson(response.data as Map<String, dynamic>);
  });

  /// Phone: SMS code sent if the account exists. Email: reset link emailed.
  Future<void> forgotPassword({String? phoneNumber, String? email}) =>
      _call(() async {
        await _dio.post(
          '/auth/password/forgot',
          data: {'phoneNumber': ?phoneNumber, 'email': ?email},
        );
      });

  Future<void> resetPassword({
    required String phoneNumber,
    required String code,
    required String newPassword,
  }) => _call(() async {
    await _dio.post(
      '/auth/password/reset',
      data: {
        'phoneNumber': phoneNumber,
        'code': code,
        'newPassword': newPassword,
      },
    );
  });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    bool signOutOtherDevices = false,
  }) => _call(() async {
    await _dio.post(
      '/auth/password/change',
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'signOutOtherDevices': signOutOtherDevices,
      },
    );
  });

  /// First password after a code sign-in; [email] is added when the
  /// account has none yet.
  Future<void> setPassword(String newPassword, {String? email}) => _call(() async {
    await _dio.post('/auth/password/set', data: {
      'newPassword': newPassword,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
    });
  });

  Future<void> logout({bool allDevices = false}) => _call(() async {
    await _dio.post('/auth/logout', data: {if (allDevices) 'allDevices': true});
  });
}
