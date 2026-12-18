import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../data/contacts_repository.dart';
import '../../data/order_repository.dart';
import '../../models/contact.dart';
import '../../models/order.dart';
import 'contact_utils.dart';
import 'filtered_orders_page.dart';
import 'recurring_schedule_sheet.dart';
import '../../core/utils/date_format.dart';

/// One schedule: summary plus pause/resume, send now, edit, delete.
class RecurringOrderCard extends ConsumerWidget {
  const RecurringOrderCard({super.key, required this.recurring, required this.onChanged, this.admin = false});

  final RecurringOrder recurring;
  final VoidCallback onChanged;
  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = recurring;
    final repo = ref.read(contactsRepositoryProvider);
    Future<void> act(Future<void> Function() f, String done) async {
      try {
        await f();
        if (context.mounted) showSnack(context, done);
        onChanged();
      } catch (e) {
        if (context.mounted) showSnack(context, errorText(e));
      }
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(r.isActive ? 'Active' : 'Paused'),
              ),
            ],
          ),
          if (admin && r.ownerName != null)
            Text('By ${r.ownerName} (${r.ownerPhone})', style: TextStyle(color: context.colors.textMuted, fontSize: 13)),
          Text('To ${r.receiverSummary}', style: TextStyle(color: context.colors.textMuted, fontSize: 13)),
          Text(r.scheduleText, style: TextStyle(color: context.colors.textMuted, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            '${r.isActive && r.nextRunAt != null ? 'Next: ${formatDateTime(r.nextRunAt)}' : 'No upcoming run'} · ${r.runCount} created',
            style: const TextStyle(fontSize: 13),
          ),
          if (r.lastError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Last run failed: ${r.lastError}', style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              if (!admin)
                TextButton.icon(
                  icon: const Icon(LucideIcons.send, size: 16),
                  label: const Text('Send now'),
                  onPressed: () async {
                    try {
                      final order = await repo.runRecurring(r.id);
                      onChanged();
                      if (context.mounted) context.push('/orders/${order.id}');
                    } catch (e) {
                      if (context.mounted) showSnack(context, errorText(e));
                    }
                  },
                ),
              TextButton.icon(
                icon: Icon(r.isActive ? LucideIcons.pause : LucideIcons.play, size: 16),
                label: Text(r.isActive ? 'Pause' : 'Resume'),
                onPressed: () => act(
                  () => admin
                      ? repo.adminSetRecurringActive(r.id, !r.isActive)
                      : repo.updateRecurring(r.id, {'isActive': !r.isActive}),
                  r.isActive ? 'Paused' : 'Resumed',
                ),
              ),
              TextButton.icon(
                icon: const Icon(LucideIcons.list, size: 16),
                label: const Text('Orders'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => FilteredOrdersPage(title: r.name, recurringOrderId: r.id, admin: admin),
                )),
              ),
              if (!admin) ...[
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(LucideIcons.pencil, size: 18),
                  onPressed: () async {
                    final saved = await showRecurringScheduleSheet(context, existing: r);
                    if (saved != null) onChanged();
                  },
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(LucideIcons.trash2, size: 18),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Delete schedule?'),
                        content: const Text('Orders already created stay.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                        ],
                      ),
                    );
                    if (ok == true) await act(() => repo.deleteRecurring(r.id), 'Deleted');
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class RecurringOrdersPage extends ConsumerStatefulWidget {
  const RecurringOrdersPage({super.key});

  @override
  ConsumerState<RecurringOrdersPage> createState() => _RecurringOrdersPageState();
}

class _RecurringOrdersPageState extends ConsumerState<RecurringOrdersPage> {
  late Future<(List<RecurringOrder>, List<Order>)> _future = _load();

  Future<(List<RecurringOrder>, List<Order>)> _load() async {
    final results = await Future.wait([
      ref.read(contactsRepositoryProvider).recurring(),
      ref.read(orderRepositoryProvider).list(role: OrderRoleFilter.sent, pageSize: 8),
    ]);
    return (results[0] as List<RecurringOrder>, (results[1] as dynamic).data as List<Order>);
  }

  void _refresh() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring shipments')),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
          final (schedules, recent) = snap.data!;
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (schedules.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No recurring shipments yet. Pick a past shipment below, or use "Make recurring" on any shipment.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final r in schedules) ...[
                  RecurringOrderCard(recurring: r, onChanged: _refresh),
                  const SizedBox(height: 10),
                ],
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Repeat a recent shipment', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final o in recent)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(o.trackingNumber, style: const TextStyle(fontFamily: 'monospace')),
                      subtitle: Text('To ${o.receiverName} · ${o.receiverPhoneNumber}'),
                      trailing: TextButton.icon(
                        icon: const Icon(LucideIcons.repeat, size: 16),
                        label: const Text('Repeat'),
                        onPressed: () async {
                          final saved = await showRecurringScheduleSheet(
                            context,
                            fromOrderId: o.id,
                            defaultName: 'To ${o.receiverName}',
                          );
                          if (saved != null) _refresh();
                        },
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
