import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/payouts_repository.dart';
import '../../../models/payout.dart';
import '../widgets/admin_data_table.dart';
import 'admin_payout_detail_page.dart';
import 'create_payout_page.dart';

Widget payoutStatusPill(BuildContext context, Payout p) => switch (p.status) {
  PayoutStatus.pending => const StatusPill('Pending', color: Colors.orange),
  PayoutStatus.paid => const StatusPill('Paid', color: AppColors.success),
  PayoutStatus.failed => const StatusPill('Failed', color: AppColors.danger),
};

/// Columns shared by the payouts tab and the rider profile.
List<AdminColumn<Payout>> payoutColumns({bool showRider = true}) => [
  if (showRider) AdminColumn('Rider', text: (p) => p.rider.name, sortKey: 'riderName'),
  AdminColumn('Amount', text: (p) => '${p.amount} ${p.currency}', sortKey: 'amount', numeric: true),
  AdminColumn('Orders', text: (p) => '${p.orders.length}', numeric: true),
  AdminColumn('Reference', text: (p) => p.referenceNote ?? '—'),
  AdminColumn('Created', text: (p) => fmtDate(p.createdAt), sortKey: 'createdAt'),
  AdminColumn('Paid', text: (p) => fmtDate(p.paidAt), sortKey: 'paidAt'),
  AdminColumn('Status', text: (p) => humanize(payoutStatusToJson(p.status)), cell: payoutStatusPill, sortKey: 'status'),
];

const payoutFilterFields = [
  AdminFilterField.choice('status', 'Status', [
    AdminFilterOption('PENDING', 'Pending'),
    AdminFilterOption('PAID', 'Paid'),
    AdminFilterOption('FAILED', 'Failed'),
  ]),
  AdminFilterField.numberRange('minAmount', 'maxAmount', 'Amount (Rs)'),
  AdminFilterField.dateRange('createdFrom', 'createdTo', 'Created'),
  AdminFilterField.dateRange('paidFrom', 'paidTo', 'Paid on'),
];

class AdminPayoutsPage extends ConsumerStatefulWidget {
  const AdminPayoutsPage({super.key});

  @override
  ConsumerState<AdminPayoutsPage> createState() => _AdminPayoutsPageState();
}

class _AdminPayoutsPageState extends ConsumerState<AdminPayoutsPage> {
  final _table = AdminTableController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 80),
        child: FloatingActionButton(
          tooltip: 'New payout',
          onPressed: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreatePayoutPage()));
            _table.refresh();
          },
          child: const Icon(LucideIcons.plus),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 72, 0),
              child: Text('Payouts', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: AdminDataTable<Payout>(
                controller: _table,
                bottomPadding: 140,
                fetch: (q) => ref.read(payoutsRepositoryProvider).query(q),
                searchHint: 'Rider name, phone or reference',
                initialSortBy: 'createdAt',
                quickFilters: const [
                  AdminQuickFilter('All', {'status': null}),
                  AdminQuickFilter('Pending', {'status': 'PENDING'}),
                  AdminQuickFilter('Paid', {'status': 'PAID'}),
                  AdminQuickFilter('Failed', {'status': 'FAILED'}),
                ],
                filterFields: const [AdminFilterField.rider('riderId', 'Rider'), ...payoutFilterFields],
                onRowTap: (p) async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminPayoutDetailPage(payoutId: p.id)));
                  _table.refresh();
                },
                compactSubtitle: (p) => '${p.orders.length} order(s) · ${fmtDate(p.createdAt)} · ${p.amount} ${p.currency}',
                compactTrailing: payoutStatusPill,
                columns: payoutColumns(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
