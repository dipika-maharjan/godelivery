/// The signed-in admin's permissions (`GET /admin-roles/me`).
class AdminAccess {
  const AdminAccess({
    required this.isAdmin,
    required this.isSuperAdmin,
    this.roleId,
    this.roleName,
    required this.permissions,
  });

  factory AdminAccess.fromJson(Map<String, dynamic> json) => AdminAccess(
        isAdmin: json['isAdmin'] as bool,
        isSuperAdmin: json['isSuperAdmin'] as bool,
        roleId: json['roleId'] as String?,
        roleName: json['roleName'] as String?,
        permissions: (json['permissions'] as List).cast<String>(),
      );

  static const none = AdminAccess(isAdmin: false, isSuperAdmin: false, permissions: []);

  final bool isAdmin;
  final bool isSuperAdmin;
  final String? roleId;
  final String? roleName;
  final List<String> permissions;

  /// True for super admins or when every permission is held.
  bool can(String permission, [String? and]) {
    if (permissions.contains('*')) return true;
    return permissions.contains(permission) && (and == null || permissions.contains(and));
  }

  bool canAny(List<String> perms) => perms.any(can);
}

class AdminRole {
  const AdminRole({
    required this.id,
    required this.name,
    this.description,
    required this.permissions,
    required this.userCount,
  });

  factory AdminRole.fromJson(Map<String, dynamic> json) => AdminRole(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        permissions: (json['permissions'] as List).cast<String>(),
        userCount: (json['userCount'] as num).toInt(),
      );

  final String id;
  final String name;
  final String? description;
  final List<String> permissions;
  final int userCount;
}

class AdminMember {
  const AdminMember({
    required this.id,
    required this.name,
    required this.phoneNumber,
    this.adminRoleId,
    this.adminRoleName,
    required this.isSuperAdmin,
  });

  factory AdminMember.fromJson(Map<String, dynamic> json) => AdminMember(
        id: json['id'] as String,
        name: json['name'] as String,
        phoneNumber: json['phoneNumber'] as String,
        adminRoleId: json['adminRoleId'] as String?,
        adminRoleName: json['adminRoleName'] as String?,
        isSuperAdmin: json['isSuperAdmin'] as bool,
      );

  final String id;
  final String name;
  final String phoneNumber;
  final String? adminRoleId;
  final String? adminRoleName;
  final bool isSuperAdmin;
}

class PermissionResource {
  const PermissionResource({required this.key, required this.label, required this.actions});

  factory PermissionResource.fromJson(Map<String, dynamic> json) => PermissionResource(
        key: json['key'] as String,
        label: json['label'] as String,
        actions: (json['actions'] as List).cast<String>(),
      );

  final String key;
  final String label;
  final List<String> actions;
}
