import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(ref.watch(dioProvider));
});

class AccountDeletionCheck {
  const AccountDeletionCheck({
    required this.canDelete,
    required this.blockers,
    required this.warnings,
  });

  factory AccountDeletionCheck.fromJson(Map<String, dynamic> json) {
    return AccountDeletionCheck(
      canDelete: json['canDelete'] as bool? ?? false,
      blockers: (json['blockers'] as List? ?? const []).cast<String>(),
      warnings: (json['warnings'] as List? ?? const []).cast<String>(),
    );
  }

  final bool canDelete;
  final List<String> blockers;
  final List<String> warnings;
}

class UserReport {
  const UserReport({
    required this.id,
    required this.targetType,
    required this.reason,
    required this.details,
    required this.status,
    required this.createdAt,
    this.trackingNumber,
    this.resolutionNote,
    this.reporterName,
    this.reportedUserId,
    this.reportedUserName,
    this.reportedUserStatus,
  });

  factory UserReport.fromJson(Map<String, dynamic> json) {
    final order = json['order'] as Map<String, dynamic>?;
    final reporter = json['reporter'] as Map<String, dynamic>?;
    final reported = json['reportedUser'] as Map<String, dynamic>?;
    return UserReport(
      id: json['id'] as String,
      targetType: json['targetType'] as String,
      reason: json['reason'] as String,
      details: json['details'] as String? ?? '',
      status: json['status'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      trackingNumber: order?['trackingNumber'] as String?,
      resolutionNote: json['resolutionNote'] as String?,
      reporterName: reporter?['name'] as String?,
      reportedUserId: reported?['id'] as String?,
      reportedUserName: reported?['name'] as String?,
      reportedUserStatus: reported?['status'] as String?,
    );
  }

  final String id;
  final String targetType;
  final String reason;
  final String details;
  final String status;
  final DateTime createdAt;
  final String? trackingNumber;
  final String? resolutionNote;
  // Admin list only.
  final String? reporterName;
  final String? reportedUserId;
  final String? reportedUserName;
  final String? reportedUserStatus;
}

/// Labels for the API's ReportReason values, in the order shown to users.
const reportReasons = <String, String>{
  'SAFETY': 'Safety concern',
  'HARASSMENT': 'Harassment or threats',
  'RUDE_BEHAVIOUR': 'Rude or unprofessional behaviour',
  'FRAUD': 'Fraud or scam',
  'DAMAGED_OR_MISSING': 'Parcel damaged or missing',
  'PROHIBITED_ITEM': 'Prohibited or dangerous item',
  'INAPPROPRIATE_CONTENT': 'Offensive notes or photos',
  'OTHER': 'Something else',
};

class AccountRepository {
  AccountRepository(this._dio);

  final Dio _dio;

  Future<AccountDeletionCheck> deletionCheck() async {
    try {
      final response = await _dio.get('/account/deletion-check');
      return AccountDeletionCheck.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Pretty-printed JSON of everything the API holds about the user.
  Future<String> exportData() async {
    try {
      final response = await _dio.get('/account/export');
      return const JsonEncoder.withIndent('  ').convert(response.data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> deactivate({String? reason}) async {
    try {
      await _dio.post(
        '/account/deactivate',
        data: {if (reason != null && reason.isNotEmpty) 'reason': reason},
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> delete({required String confirmation, String? reason}) async {
    try {
      await _dio.delete(
        '/account',
        data: {
          'confirmation': confirmation,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> report({
    required String orderId,
    required String targetType,
    required String reason,
    required String details,
  }) async {
    try {
      await _dio.post(
        '/reports',
        data: {
          'orderId': orderId,
          'targetType': targetType,
          'reason': reason,
          'details': details,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<UserReport>> myReports() async {
    try {
      final response = await _dio.get('/reports/mine');
      return (response.data as List)
          .map((e) => UserReport.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  // ---- Admin ----

  Future<List<UserReport>> adminReports({String? status}) async {
    try {
      final response = await _dio.get(
        '/reports',
        queryParameters: {
          'page': 1,
          'pageSize': 50,
          if (status != null) 'status': status,
        },
      );
      final data = (response.data as Map<String, dynamic>)['data'] as List;
      return data
          .map((e) => UserReport.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> updateReport(
    String id, {
    required String status,
    String? resolutionNote,
  }) async {
    try {
      await _dio.patch(
        '/reports/$id',
        data: {
          'status': status,
          if (resolutionNote != null) 'resolutionNote': resolutionNote,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> setUserStatus(
    String userId, {
    required String status,
    String? reason,
  }) async {
    try {
      await _dio.patch(
        '/users/$userId/status',
        data: {
          'status': status,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}
