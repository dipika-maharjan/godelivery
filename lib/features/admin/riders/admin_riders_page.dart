import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/riders_repository.dart';
import '../../../models/rider.dart';
import '../widgets/admin_data_table.dart';
import 'admin_rider_detail_page.dart';
import 'onboard_rider_page.dart';

const _vehicleOptions = [
  AdminFilterOption('ON_FOOT', 'On foot'),
  AdminFilterOption('BICYCLE', 'Bicycle'),
  AdminFilterOption('MOTORBIKE', 'Motorbike'),
  AdminFilterOption('CAR', 'Car'),
  AdminFilterOption('VAN', 'Van'),
  AdminFilterOption('TRUCK', 'Truck'),
];

class AdminRidersPage extends ConsumerStatefulWidget {
  const AdminRidersPage({super.key});

  @override
  ConsumerState<AdminRidersPage> createState() => _AdminRidersPageState();
}

class _AdminRidersPageState extends ConsumerState<AdminRidersPage> {
  final _table = AdminTableController();

  Widget _status(BuildContext context, Rider r) {
    if (!r.isActive) return const StatusPill('Suspended', color: AppColors.danger);
    if (r.isAvailable) return const StatusPill('Available', color: AppColors.success);
    return const StatusPill('Offline');
  }

  Future<void> _open(Rider r) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminRiderDetailPage(riderId: r.id)));
    _table.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 80),
        child: FloatingActionButton(
          tooltip: 'Onboard rider',
          onPressed: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnboardRiderPage()));
            _table.refresh();
          },
          child: const Icon(LucideIcons.userPlus),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 72, 0),
              child: Text('Riders', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: AdminDataTable<Rider>(
                controller: _table,
                bottomPadding: 140,
                fetch: (q) => ref.read(ridersRepositoryProvider).query(q),
                searchHint: 'Name, phone, email or plate',
                initialSortBy: 'createdAt',
                quickFilters: const [
                  AdminQuickFilter('All', {'isActive': null, 'isAvailable': null, 'suspended': null}),
                  AdminQuickFilter('Active', {'isActive': 'true', 'isAvailable': null, 'suspended': null}),
                  AdminQuickFilter('Available now', {'isAvailable': 'true', 'isActive': null, 'suspended': null}),
                  AdminQuickFilter('Suspended', {'suspended': 'true', 'isActive': null, 'isAvailable': null}),
                ],
                filterFields: const [
                  AdminFilterField.choice('vehicleType', 'Vehicle', _vehicleOptions),
                  AdminFilterField.boolean('isActive', 'Account', yes: 'Active', no: 'Inactive'),
                  AdminFilterField.boolean('isAvailable', 'Availability', yes: 'Available', no: 'Offline'),
                  AdminFilterField.boolean('suspended', 'Suspended'),
                  AdminFilterField.boolean('hasLocation', 'Has live location'),
                  AdminFilterField.dateRange('createdFrom', 'createdTo', 'Joined'),
                ],
                onRowTap: _open,
                compactLeading: (context, r) => CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.16),
                  child: Icon(LucideIcons.bike, size: 18, color: context.colors.text),
                ),
                compactSubtitle: (r) => '${vehicleTypeLabel(r.vehicleType)} · ${r.phoneNumber}',
                compactTrailing: _status,
                columns: [
                  AdminColumn('Name', text: (r) => r.name, sortKey: 'name'),
                  AdminColumn('Phone', text: (r) => r.phoneNumber, sortKey: 'phoneNumber'),
                  AdminColumn('Vehicle', text: (r) => vehicleTypeLabel(r.vehicleType), sortKey: 'vehicleType'),
                  AdminColumn('Plate', text: (r) => r.vehiclePlateNumber ?? '—'),
                  AdminColumn('Available', text: (r) => r.isAvailable ? 'Yes' : 'No', sortKey: 'isAvailable'),
                  AdminColumn('Last seen', text: (r) => fmtDate(r.currentLocation?.updatedAt, time: true), sortKey: 'locationUpdatedAt'),
                  AdminColumn('Joined', text: (r) => fmtDate(r.createdAt), sortKey: 'createdAt'),
                  AdminColumn('Status', text: (r) => r.isActive ? 'Active' : 'Suspended', cell: _status, sortKey: 'isActive'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
