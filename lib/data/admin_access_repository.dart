import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/admin_access.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';

final adminAccessRepositoryProvider = Provider<AdminAccessRepository>((ref) {
  return AdminAccessRepository(ref.watch(dioProvider));
});

/// Current admin's permissions; re-fetched when the signed-in user changes.
final adminAccessProvider = FutureProvider<AdminAccess>((ref) async {
  final user = ref.watch(authControllerProvider.select((s) => s.user));
  if (user == null || user.role != UserRole.admin) return AdminAccess.none;
  try {
    return await ref.watch(adminAccessRepositoryProvider).me();
  } catch (_) {
    return AdminAccess.none;
  }
});

/// `/admin-roles*` — admin RBAC.
class AdminAccessRepository {
  AdminAccessRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<AdminAccess> me() => _run(() async {
        final r = await _dio.get('/admin-roles/me');
        return AdminAccess.fromJson(r.data as Map<String, dynamic>);
      });

  Future<List<PermissionResource>> catalog() => _run(() async {
        final r = await _dio.get('/admin-roles/catalog');
        return ((r.data as Map<String, dynamic>)['resources'] as List)
            .map((e) => PermissionResource.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<List<AdminRole>> roles() => _run(() async {
        final r = await _dio.get('/admin-roles');
        return (r.data as List).map((e) => AdminRole.fromJson(e as Map<String, dynamic>)).toList();
      });

  Future<void> createRole({required String name, String? description, required List<String> permissions}) => _run(() async {
        await _dio.post('/admin-roles', data: {
          'name': name,
          if (description != null && description.isNotEmpty) 'description': description,
          'permissions': permissions,
        });
      });

  Future<void> updateRole(String id, {String? name, String? description, List<String>? permissions}) => _run(() async {
        await _dio.patch('/admin-roles/$id', data: {
          if (name != null) 'name': name,
          if (description != null) 'description': description,
          if (permissions != null) 'permissions': permissions,
        });
      });

  Future<void> deleteRole(String id) => _run(() async {
        await _dio.delete('/admin-roles/$id');
      });

  Future<List<AdminMember>> members() => _run(() async {
        final r = await _dio.get('/admin-roles/members');
        return (r.data as List).map((e) => AdminMember.fromJson(e as Map<String, dynamic>)).toList();
      });

  /// roleId null = super admin.
  Future<void> assign(String userId, String? roleId) => _run(() async {
        await _dio.patch('/admin-roles/members/$userId', data: {'adminRoleId': roleId});
      });
}
