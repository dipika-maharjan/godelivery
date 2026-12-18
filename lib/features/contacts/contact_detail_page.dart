import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../data/contacts_repository.dart';
import '../../data/order_repository.dart';
import '../../models/contact.dart';
import '../../models/order.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/order_list_tile.dart';
import 'contact_form_page.dart';
import 'contact_utils.dart';
import 'contacts_page.dart' show sendToContact;
import 'recurring_orders_page.dart';
import 'recurring_schedule_sheet.dart';
import '../../core/utils/date_format.dart';

class ContactDetailPage extends ConsumerStatefulWidget {
  const ContactDetailPage({super.key, required this.contactId});

  final String contactId;

  @override
  ConsumerState<ContactDetailPage> createState() => _ContactDetailPageState();
}

class _ContactDetailPageState extends ConsumerState<ContactDetailPage> {
  late Future<(Contact, List<Order>, List<RecurringOrder>)> _future = _load();

  Future<(Contact, List<Order>, List<RecurringOrder>)> _load() async {
    final repo = ref.read(contactsRepositoryProvider);
    final results = await Future.wait([
      repo.get(widget.contactId),
      ref.read(orderRepositoryProvider).list(role: OrderRoleFilter.all, contactId: widget.contactId, pageSize: 50),
      repo.recurring(),
    ]);
    final schedules = (results[2] as List<RecurringOrder>).where((r) => r.contactId == widget.contactId).toList();
    return (results[0] as Contact, (results[1] as dynamic).data as List<Order>, schedules);
  }

  void _refresh() => setState(() => _future = _load());

  Future<void> _delete(Contact c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete ${c.name}?'),
        content: const Text('Shipments already sent are not affected.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(contactsRepositoryProvider).delete(c.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authControllerProvider).user?.id;
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) return Scaffold(appBar: AppBar(), body: Center(child: Text(errorText(snap.error!))));
        final (c, orders, schedules) = snap.data!;
        return Scaffold(
          appBar: AppBar(
            title: Text(c.name),
            actions: [
              IconButton(
                tooltip: c.isFavorite ? 'Remove favourite' : 'Favourite',
                icon: Icon(LucideIcons.star, color: c.isFavorite ? Colors.amber : null),
                onPressed: () async {
                  await ref.read(contactsRepositoryProvider).update(c.id, isFavorite: !c.isFavorite);
                  _refresh();
                },
              ),
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(LucideIcons.pencil),
                onPressed: () async {
                  final saved = await Navigator.of(context).push<Contact>(
                    MaterialPageRoute(builder: (_) => ContactFormPage(contact: c)),
                  );
                  if (saved != null) _refresh();
                },
              ),
              IconButton(tooltip: 'Delete', icon: const Icon(LucideIcons.trash2), onPressed: () => _delete(c)),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (c.nickname != null) Text(c.nickname!, style: TextStyle(color: context.colors.textMuted)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.phone),
                  title: Text(c.phoneNumber),
                  subtitle: c.alternatePhone == null ? null : Text('Other: ${c.alternatePhone}'),
                  trailing: IconButton(
                    icon: const Icon(LucideIcons.phoneCall),
                    onPressed: () => launchUrl(Uri.parse('tel:${c.phoneNumber}')),
                  ),
                ),
                if (c.email != null)
                  ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(LucideIcons.mail), title: Text(c.email!)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.mapPin),
                  title: Text(c.location == null ? 'No saved address' : c.location!.addressLine),
                  subtitle: c.location?.landmark == null ? null : Text(c.location!.landmark!),
                ),
                if (c.tags.isNotEmpty)
                  Wrap(spacing: 6, children: [for (final t in c.tags) Chip(label: Text(t))]),
                if (c.notes != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(c.notes!)),
                const SizedBox(height: 8),
                Text(
                  '${c.orderCount} sent${c.lastOrderedAt != null ? ' · last ${formatDateTime(c.lastOrderedAt)}' : ''}'
                  '${c.isRegistered ? ' · on GoDelivery' : ''}',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(LucideIcons.send),
                  label: const Text('Send shipment'),
                  onPressed: () async {
                    await sendToContact(context, c);
                    _refresh();
                  },
                ),
                if (schedules.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text('Recurring', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final r in schedules) ...[
                    RecurringOrderCard(recurring: r, onChanged: _refresh),
                    const SizedBox(height: 8),
                  ],
                ],
                const SizedBox(height: 24),
                Text('Shipments with ${c.name}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (orders.isEmpty) const Text('No shipments yet.'),
                for (final o in orders) ...[
                  OrderListTile(
                    order: o,
                    counterpartyLabel: o.senderId == me ? 'To' : 'From',
                    counterpartyName: o.senderId == me ? o.receiverName : (o.senderName ?? c.name),
                    onTap: () => context.push('/orders/${o.id}'),
                    onLongPress: o.senderId == me
                        ? () async {
                            final saved = await showRecurringScheduleSheet(context, fromOrderId: o.id, defaultName: 'To ${c.name}');
                            if (saved != null) _refresh();
                          }
                        : null,
                  ),
                  const SizedBox(height: 8),
                ],
                if (orders.isNotEmpty)
                  Text('Long-press one of your shipments to repeat it on a schedule.', style: TextStyle(color: context.colors.textMuted, fontSize: 12)),
              ],
            ),
          ),
        );
      },
    );
  }
}
