import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/account_repository.dart';

final _adminReportsProvider = FutureProvider.autoDispose
    .family<List<UserReport>, String?>((ref, status) {
      return ref.watch(accountRepositoryProvider).adminReports(status: status);
    });

const _statuses = ['OPEN', 'IN_REVIEW', 'RESOLVED', 'DISMISSED'];

/// Reports users filed from an order. Review within 24 hours; suspend the
/// reported account from here when needed.
class AdminReportsPage extends ConsumerStatefulWidget {
  const AdminReportsPage({super.key});

  @override
  ConsumerState<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends ConsumerState<AdminReportsPage> {
  String? _filter = 'OPEN';

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(_adminReportsProvider(_filter));
    return Scaffold(
      appBar: AppBar(title: const Text('User reports')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                for (final s in [null, ..._statuses])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s == null ? 'All' : s.replaceAll('_', ' ')),
                      selected: _filter == s,
                      onSelected: (_) => setState(() => _filter = s),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async =>
                  ref.invalidate(_adminReportsProvider(_filter)),
              child: reports.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        e is ApiException ? e.message : 'Something went wrong.',
                      ),
                    ),
                  ],
                ),
                data: (items) => items.isEmpty
                    ? ListView(
                        children: const [
                          Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: Text('No reports here.')),
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                        itemCount: items.length,
                        itemBuilder: (_, i) => _AdminReportCard(
                          report: items[i],
                          onChanged: () =>
                              ref.invalidate(_adminReportsProvider(_filter)),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminReportCard extends ConsumerStatefulWidget {
  const _AdminReportCard({required this.report, required this.onChanged});

  final UserReport report;
  final VoidCallback onChanged;

  @override
  ConsumerState<_AdminReportCard> createState() => _AdminReportCardState();
}

class _AdminReportCardState extends ConsumerState<_AdminReportCard> {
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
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
                  color: r.status == 'OPEN'
                      ? AppColors.danger
                      : context.colors.textMuted,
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
              DateFormat.yMMMd().add_jm().format(r.createdAt),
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
                      : () => _run(
                          () => repo.updateReport(r.id, status: s),
                          'Marked ${s.replaceAll('_', ' ').toLowerCase()}',
                        ),
                  child: Text(s.replaceAll('_', ' ')),
                ),
              if (r.reportedUserId != null &&
                  r.reportedUserStatus != 'DELETED')
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: suspended
                        ? AppColors.success
                        : AppColors.danger,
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
