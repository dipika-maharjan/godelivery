import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_users_repository.dart';
import '../../../models/admin_user.dart';
import '../../../models/user.dart';
import '../widgets/admin_data_table.dart';
import 'admin_user_detail_page.dart';
import 'create_admin_page.dart';

String _roleLabel(UserRole role) => switch (role) {
  UserRole.customer => 'Customer',
  UserRole.rider => 'Rider',
  UserRole.admin => 'Admin',
};

class AdminUsersPage extends ConsumerStatefulWidget {
  const AdminUsersPage({super.key});

  @override
  ConsumerState<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends ConsumerState<AdminUsersPage> {
  final _table = AdminTableController();

  Widget _role(BuildContext context, AdminUserSummary u) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: context.colors.cardAlt, borderRadius: BorderRadius.circular(20)),
    child: Text(_roleLabel(u.role), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Users'),
        actions: [
          IconButton(
            tooltip: 'Create admin',
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateAdminPage()));
              _table.refresh();
            },
            icon: const Icon(LucideIcons.userPlus),
          ),
        ],
      ),
      body: AdminDataTable<AdminUserSummary>(
        controller: _table,
        fetch: (q) => ref.read(adminUsersRepositoryProvider).query(q),
        searchHint: 'Search name, phone, email, or shop',
        initialSortBy: 'createdAt',
        quickFilters: const [
          AdminQuickFilter('All', {'role': null}),
          AdminQuickFilter('Customers', {'role': 'CUSTOMER'}),
          AdminQuickFilter('Riders', {'role': 'RIDER'}),
          AdminQuickFilter('Admins', {'role': 'ADMIN'}),
        ],
        filterFields: const [
          AdminFilterField.choice('status', 'Account status', [
            AdminFilterOption('ACTIVE', 'Active'),
            AdminFilterOption('DEACTIVATED', 'Deactivated'),
            AdminFilterOption('SUSPENDED', 'Suspended'),
            AdminFilterOption('DELETED', 'Deleted'),
          ]),
          AdminFilterField.boolean('hasShop', 'Has shop'),
          AdminFilterField.text('shopName', 'Shop name'),
          AdminFilterField.boolean('phoneVerified', 'Phone verified'),
          AdminFilterField.boolean('hasEmail', 'Has email'),
          AdminFilterField.dateRange('createdFrom', 'createdTo', 'Joined'),
        ],
        onRowTap: (u) async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminUserDetailPage(userId: u.id)));
          _table.refresh();
        },
        compactSubtitle: (u) => u.shopName ?? u.phoneNumber,
        compactTrailing: _role,
        columns: [
          AdminColumn('Name', text: (u) => u.name, sortKey: 'name'),
          AdminColumn('Phone', text: (u) => u.phoneNumber, sortKey: 'phoneNumber'),
          AdminColumn('Email', text: (u) => u.email ?? '—', sortKey: 'email'),
          AdminColumn('Shop', text: (u) => u.shopName ?? '—', sortKey: 'shopName'),
          AdminColumn('Sent', text: (u) => '${u.sentOrdersCount}', sortKey: 'sentOrders', numeric: true),
          AdminColumn('Received', text: (u) => '${u.receivedOrdersCount}', sortKey: 'receivedOrders', numeric: true),
          AdminColumn('Deliveries', text: (u) => '${u.riderOrdersCount}', sortKey: 'totalDeliveries', numeric: true),
          AdminColumn('Joined', text: (u) => fmtDate(u.createdAt), sortKey: 'createdAt'),
          AdminColumn('Role', text: (u) => _roleLabel(u.role), cell: _role, sortKey: 'role'),
        ],
      ),
    );
  }
}
