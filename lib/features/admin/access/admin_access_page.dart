import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/admin_access_repository.dart';
import '../../../models/admin_access.dart';
import '../../../providers/auth_provider.dart';
import '../widgets/admin_gate.dart';

class _AccessData {
  const _AccessData(this.roles, this.members, this.catalog);
  final List<AdminRole> roles;
  final List<AdminMember> members;
  final List<PermissionResource> catalog;
}

final _accessDataProvider = FutureProvider.autoDispose<_AccessData>((ref) async {
  final repo = ref.watch(adminAccessRepositoryProvider);
  final results = await Future.wait([repo.roles(), repo.members(), repo.catalog()]);
  return _AccessData(results[0] as List<AdminRole>, results[1] as List<AdminMember>, results[2] as List<PermissionResource>);
});

String _err(Object e) => e is ApiException ? e.message : 'Something went wrong.';

/// Admin RBAC: roles (permission sets) and which admin has which role.
class AdminAccessPage extends ConsumerWidget {
  const AdminAccessPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(adminAccessProvider).value ?? AdminAccess.none;
    if (!access.can('rbac:read')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin access')),
        body: const NoAccessView(what: 'admin roles'),
      );
    }
    final data = ref.watch(_accessDataProvider);
    final myId = ref.watch(authControllerProvider).user?.id;
    bool holds(String p) => access.can(p);
    bool within(AdminRole r) => r.permissions.every(holds);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin access'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Admins'),
              Tab(text: 'Roles'),
            ],
          ),
        ),
        body: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(_err(e))),
          data: (d) => TabBarView(
            children: [
              RefreshIndicator(
                onRefresh: () async => ref.invalidate(_accessDataProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: d.members.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final m = d.members[i];
                    final self = m.id == myId;
                    final locked = self || !access.can('rbac:update') || (m.isSuperAdmin && !access.isSuperAdmin);
                    final current = m.isSuperAdmin ? '__super' : m.adminRoleId;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(self ? '${m.name} (you)' : m.name),
                      subtitle: Text(m.phoneNumber),
                      trailing: locked
                          ? Text(
                              m.isSuperAdmin ? 'Super admin' : (m.adminRoleName ?? ''),
                              style: TextStyle(color: context.colors.textMuted),
                            )
                          : DropdownButton<String>(
                              value: current,
                              underline: const SizedBox.shrink(),
                              items: [
                                if (access.isSuperAdmin || m.isSuperAdmin)
                                  const DropdownMenuItem(value: '__super', child: Text('Super admin')),
                                for (final r in d.roles.where((r) => within(r) || r.id == m.adminRoleId))
                                  DropdownMenuItem(value: r.id, enabled: within(r), child: Text(r.name)),
                              ],
                              onChanged: (v) async {
                                if (v == null || v == current) return;
                                try {
                                  await ref.read(adminAccessRepositoryProvider).assign(m.id, v == '__super' ? null : v);
                                  ref.invalidate(_accessDataProvider);
                                } catch (e) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
                                }
                              },
                            ),
                    );
                  },
                ),
              ),
              Scaffold(
                floatingActionButton: access.can('rbac:create')
                    ? FloatingActionButton.extended(
                        heroTag: 'new-role',
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        onPressed: () async {
                          final saved = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => _RoleEditorPage(catalog: d.catalog, holds: holds),
                            ),
                          );
                          if (saved == true) ref.invalidate(_accessDataProvider);
                        },
                        icon: const Icon(LucideIcons.plus),
                        label: const Text('New role'),
                      )
                    : null,
                body: d.roles.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No roles yet. Every admin is a super admin until you create roles and assign them.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        itemCount: d.roles.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final r = d.roles[i];
                          final editable = within(r) && (access.isSuperAdmin || r.id != access.roleId);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(r.name),
                            subtitle: Text('${r.permissions.length} permission(s) · ${r.userCount} admin(s)'),
                            trailing: editable && access.can('rbac:delete')
                                ? IconButton(
                                    icon: const Icon(LucideIcons.trash2),
                                    onPressed: () async {
                                      try {
                                        await ref.read(adminAccessRepositoryProvider).deleteRole(r.id);
                                        ref.invalidate(_accessDataProvider);
                                      } catch (e) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
                                      }
                                    },
                                  )
                                : null,
                            onTap: editable && access.can('rbac:update')
                                ? () async {
                                    final saved = await Navigator.of(context).push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) => _RoleEditorPage(catalog: d.catalog, holds: holds, role: r),
                                      ),
                                    );
                                    if (saved == true) ref.invalidate(_accessDataProvider);
                                  }
                                : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleEditorPage extends ConsumerStatefulWidget {
  const _RoleEditorPage({required this.catalog, required this.holds, this.role});

  final List<PermissionResource> catalog;
  final bool Function(String) holds;
  final AdminRole? role;

  @override
  ConsumerState<_RoleEditorPage> createState() => _RoleEditorPageState();
}

class _RoleEditorPageState extends ConsumerState<_RoleEditorPage> {
  late final _name = TextEditingController(text: widget.role?.name ?? '');
  late final _desc = TextEditingController(text: widget.role?.description ?? '');
  late final Set<String> _perms = {...?widget.role?.permissions};
  bool _saving = false;

  static const _labels = {'read': 'View', 'create': 'Create', 'update': 'Edit', 'delete': 'Delete'};

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _toggle(String resource, String action, bool on) {
    setState(() {
      final p = '$resource:$action';
      if (on) {
        _perms.add(p);
        // Any write implies view.
        if (action != 'read' && widget.holds('$resource:read')) _perms.add('$resource:read');
      } else {
        _perms.remove(p);
        if (action == 'read') _perms.removeWhere((x) => x.startsWith('$resource:'));
      }
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(adminAccessRepositoryProvider);
      if (widget.role == null) {
        await repo.createRole(name: name, description: _desc.text.trim(), permissions: _perms.toList());
      } else {
        await repo.updateRole(widget.role!.id, name: name, description: _desc.text.trim(), permissions: _perms.toList());
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.role == null ? 'New role' : 'Edit role'),
        actions: [TextButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name, e.g. Dispatcher'),
          ),
          TextField(
            controller: _desc,
            decoration: const InputDecoration(labelText: 'Description (optional)'),
          ),
          const SizedBox(height: 16),
          for (final res in widget.catalog)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(res.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final a in res.actions)
                        FilterChip(
                          label: Text(_labels[a] ?? a),
                          selected: _perms.contains('${res.key}:$a'),
                          onSelected: widget.holds('${res.key}:$a') ? (v) => _toggle(res.key, a, v) : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          Text(
            "Greyed chips are permissions you don't hold, so you can't grant them.",
            style: TextStyle(fontSize: 12, color: context.colors.textMuted),
          ),
        ],
      ),
    );
  }
}
