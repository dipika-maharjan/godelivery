import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/admin_lists_repository.dart';
import '../widgets/admin_data_table.dart';

typedef _Row = Map<String, dynamic>;

const _statuses = ['OPEN', 'IN_REVIEW', 'RESOLVED', 'CLOSED'];

/// Admin: app feedback and bug reports, with status changes.
class AdminFeedbackPage extends ConsumerStatefulWidget {
  const AdminFeedbackPage({super.key});

  @override
  ConsumerState<AdminFeedbackPage> createState() => _AdminFeedbackPageState();
}

class _AdminFeedbackPageState extends ConsumerState<AdminFeedbackPage> {
  final _table = AdminTableController();

  Widget _pill(BuildContext context, _Row r) => StatusPill(humanize(r['status'] as String?), color: statusColor(r['status'] as String?));

  String _stars(_Row r) {
    final n = (r['rating'] as num?)?.toInt();
    return n == null ? '—' : '${'★' * n}${'☆' * (5 - n)}';
  }

  Future<void> _setStatus(_Row r, String status) async {
    try {
      await ref.read(adminListsRepositoryProvider).updateFeedback(r['id'] as String, status);
      _table.refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  void _open(_Row r) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${humanize(r['category'] as String?)} · ${_stars(r)}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 4),
              Text(fmtDate(parseDate(r['createdAt']), time: true), style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              SelectableText(r['message'] as String? ?? ''),
              if (r['orderId'] != null) ...[
                const SizedBox(height: 8),
                Text('Order: ${r['orderId']}', style: const TextStyle(fontSize: 12)),
              ],
              if (r['userId'] != null) Text('User: ${r['userId']}', style: const TextStyle(fontSize: 12)),
              if ((r['attachments'] as List?)?.isNotEmpty ?? false)
                Text('${(r['attachments'] as List).length} attachment(s)', style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _statuses.where((s) => s != r['status']))
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(sheet);
                        _setStatus(r, s);
                      },
                      child: Text('Mark ${humanize(s).toLowerCase()}'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Feedback')),
      body: AdminDataTable<_Row>(
        controller: _table,
        fetch: (q) => ref.read(adminListsRepositoryProvider).raw('/feedback', q),
        searchHint: 'Message, user or tracking #',
        initialSortBy: 'createdAt',
        quickFilters: [
          const AdminQuickFilter('All', {'status': null}),
          for (final s in _statuses) AdminQuickFilter(humanize(s), {'status': s}),
        ],
        filterFields: const [
          AdminFilterField.choice('category', 'Category', [
            AdminFilterOption('BUG', 'Bug'),
            AdminFilterOption('FEATURE_REQUEST', 'Feature request'),
            AdminFilterOption('COMPLAINT', 'Complaint'),
            AdminFilterOption('PRAISE', 'Praise'),
            AdminFilterOption('OTHER', 'Other'),
          ]),
          AdminFilterField.choice('rating', 'Rating', [
            AdminFilterOption('1', '1★'),
            AdminFilterOption('2', '2★'),
            AdminFilterOption('3', '3★'),
            AdminFilterOption('4', '4★'),
            AdminFilterOption('5', '5★'),
          ]),
          AdminFilterField.numberRange('minRating', 'maxRating', 'Rating range'),
          AdminFilterField.boolean('hasRating', 'Has rating'),
          AdminFilterField.dateRange('createdFrom', 'createdTo', 'Sent'),
        ],
        onRowTap: _open,
        compactTitle: (r) => '${humanize(r['category'] as String?)} · ${_stars(r)}',
        compactSubtitle: (r) => '${r['message'] ?? ''}',
        compactTrailing: _pill,
        columns: [
          AdminColumn('Category', text: (r) => humanize(r['category'] as String?), sortKey: 'category'),
          AdminColumn('Rating', text: _stars, sortKey: 'rating'),
          AdminColumn('Message', text: (r) => '${r['message'] ?? ''}', maxWidth: 320),
          AdminColumn('Sent', text: (r) => fmtDate(parseDate(r['createdAt']), time: true), sortKey: 'createdAt'),
          AdminColumn('Status', text: (r) => humanize(r['status'] as String?), cell: _pill, sortKey: 'status'),
        ],
      ),
    );
  }
}
