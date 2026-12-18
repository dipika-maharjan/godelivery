import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/account_repository.dart';
import '../../../data/admin_lists_repository.dart';
import '../widgets/admin_data_table.dart';
import '../../../core/utils/date_format.dart';

const _statuses = ['OPEN', 'IN_REVIEW', 'RESOLVED', 'DISMISSED'];

const reportFilterFields = [
  AdminFilterField.choice('status', 'Status', [
    AdminFilterOption('OPEN', 'Open'),
    AdminFilterOption('IN_REVIEW', 'In review'),
    AdminFilterOption('RESOLVED', 'Resolved'),
    AdminFilterOption('DISMISSED', 'Dismissed'),
  ]),
  AdminFilterField.choice('targetType', 'About', [
    AdminFilterOption('ORDER', 'Order'),
    AdminFilterOption('RIDER', 'Rider'),
    AdminFilterOption('USER', 'User'),
  ]),
  AdminFilterField.choice('reason', 'Reason', [
    AdminFilterOption('SAFETY', 'Safety concern'),
    AdminFilterOption('HARASSMENT', 'Harassment'),
    AdminFilterOption('RUDE_BEHAVIOUR', 'Rude behaviour'),
    AdminFilterOption('FRAUD', 'Fraud'),
    AdminFilterOption('DAMAGED_OR_MISSING', 'Damaged / missing'),
    AdminFilterOption('PROHIBITED_ITEM', 'Prohibited item'),
    AdminFilterOption('INAPPROPRIATE_CONTENT', 'Inappropriate content'),
    AdminFilterOption('OTHER', 'Other'),
  ]),
  AdminFilterField.dateRange('createdFrom', 'createdTo', 'Filed'),
];

Widget reportStatusPill(BuildContext context, UserReport r) => StatusPill(humanize(r.status), color: statusColor(r.status));

List<AdminColumn<UserReport>> reportColumns() => [
  AdminColumn('Reason', text: (r) => reportReasons[r.reason] ?? humanize(r.reason), sortKey: 'reason'),
  AdminColumn('About', text: (r) => humanize(r.targetType), sortKey: 'targetType'),
  AdminColumn('Details', text: (r) => r.details, maxWidth: 260),
  AdminColumn('Order', text: (r) => r.trackingNumber ?? '—'),
  AdminColumn('Reporter', text: (r) => r.reporterName ?? '—'),
  AdminColumn('Against', text: (r) => r.reportedUserName ?? '—'),
  AdminColumn('Filed', text: (r) => fmtDate(r.createdAt, time: true), sortKey: 'createdAt'),
  AdminColumn('Status', text: (r) => humanize(r.status), cell: reportStatusPill, sortKey: 'status'),
];

/// Opens one report with its actions in a bottom sheet.
Future<void> showReportSheet(BuildContext context, UserReport r, VoidCallback onChanged) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: AdminReportCard(
          report: r,
          onChanged: () {
            Navigator.of(sheet).pop();
            onChanged();
          },
        ),
      ),
    ),
  );
}

/// Reports users filed from an order. Review within 24 hours; suspend the
/// reported account from here when needed.
class AdminReportsPage extends ConsumerStatefulWidget {
  const AdminReportsPage({super.key});

  @override
  ConsumerState<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends ConsumerState<AdminReportsPage> {
  final _table = AdminTableController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('User reports')),
      body: AdminDataTable<UserReport>(
        controller: _table,
        fetch: (q) => ref.read(adminListsRepositoryProvider).list('/reports', q, UserReport.fromJson),
        searchHint: 'Details, names, phone or tracking #',
        initialSortBy: 'createdAt',
        initialFilters: const {'status': 'OPEN'},
        quickFilters: [
          const AdminQuickFilter('All', {'status': null}),
          for (final s in _statuses) AdminQuickFilter(humanize(s), {'status': s}),
        ],
        filterFields: reportFilterFields,
        onRowTap: (r) => showReportSheet(context, r, _table.refresh),
        compactTitle: (r) => '${reportReasons[r.reason] ?? r.reason} · ${r.targetType}',
        compactSubtitle: (r) =>
            [r.details, if (r.reportedUserName != null) 'against ${r.reportedUserName}', fmtDate(r.createdAt)].join(' · '),
        compactTrailing: reportStatusPill,
        columns: reportColumns(),
      ),
    );
  }
}

class AdminReportCard extends ConsumerStatefulWidget {
  const AdminReportCard({super.key, required this.report, required this.onChanged});

  final UserReport report;
  final VoidCallback onChanged;

  @override
  ConsumerState<AdminReportCard> createState() => AdminReportCardState();
}

class AdminReportCardState extends ConsumerState<AdminReportCard> {
  bool _pending = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _pending = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final repo = ref.read(accountRepositoryProvider);
    final suspended = r.reportedUserStatus == 'SUSPENDED';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${reportReasons[r.reason] ?? r.reason} · ${r.targetType}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                r.status.replaceAll('_', ' '),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: r.status == 'OPEN' ? AppColors.danger : context.colors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(r.details),
          const SizedBox(height: 8),
          Text(
            [
              if (r.trackingNumber != null) 'Order ${r.trackingNumber}',
              if (r.reporterName != null) 'by ${r.reporterName}',
              if (r.reportedUserName != null)
                'against ${r.reportedUserName}${r.reportedUserStatus != null && r.reportedUserStatus != 'ACTIVE' ? ' (${r.reportedUserStatus})' : ''}',
              formatDateTime(r.createdAt),
            ].join(' · '),
            style: TextStyle(color: context.colors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _statuses.where((s) => s != r.status))
                OutlinedButton(
                  onPressed: _pending
                      ? null
                      : () => _run(() => repo.updateReport(r.id, status: s), 'Marked ${s.replaceAll('_', ' ').toLowerCase()}'),
                  child: Text(s.replaceAll('_', ' ')),
                ),
              if (r.reportedUserId != null && r.reportedUserStatus != 'DELETED')
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: suspended ? AppColors.success : AppColors.danger,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _pending
                      ? null
                      : () => _run(
                          () => repo.setUserStatus(
                            r.reportedUserId!,
                            status: suspended ? 'ACTIVE' : 'SUSPENDED',
                            reason: suspended ? null : 'Report ${r.id}',
                          ),
                          suspended ? 'Account reactivated' : 'Account suspended',
                        ),
                  child: Text(suspended ? 'Reactivate account' : 'Suspend account'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
