import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_lists_repository.dart';
import '../../../data/admin_rider_profile_repository.dart';
import '../../../data/account_repository.dart';
import '../../../data/payouts_repository.dart';
import '../../../data/riders_repository.dart';
import '../../../models/admin_rider_profile.dart';
import '../../../models/order.dart';
import '../../../models/payout.dart';
import '../../../models/rider.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/sheet_header.dart';
import '../kyc/admin_kyc_detail_page.dart';
import '../orders/admin_order_table.dart';
import '../payouts/admin_payout_detail_page.dart';
import '../payouts/admin_payouts_page.dart';
import '../reports/admin_reports_page.dart';
import '../widgets/admin_data_table.dart';
import '../widgets/admin_files.dart';
import '../widgets/undo_redo.dart';

final _profileProvider = FutureProvider.autoDispose.family<AdminRiderProfile, String>((ref, id) {
  return ref.watch(adminRiderProfileRepositoryProvider).profile(id);
});

final _depositsProvider = FutureProvider.autoDispose.family<List<AdminCashDeposit>, String>((ref, id) {
  return ref.watch(adminRiderProfileRepositoryProvider).cashDeposits(id);
});

String _money(String value, String currency) {
  final n = double.tryParse(value);
  if (n == null) return '$currency $value';
  return '$currency ${NumberFormat('#,##0.##').format(n)}';
}

/// Opens today's assignment slip PDF for one rider.
void printTodaySlip(BuildContext context, WidgetRef ref, String riderId, String riderName) {
  final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
  openPdf(
    context,
    title: "$riderName · today's slip",
    fileName: 'slip-$today-${riderName.replaceAll(' ', '_')}.pdf',
    load: () => ref.read(adminRiderProfileRepositoryProvider).slipsPdf(riderIds: [riderId], from: today, to: today),
  );
}

/// Full admin rider profile: status, KPIs, money, orders, payouts, cash,
/// ratings, reports.
class AdminRiderDetailPage extends ConsumerStatefulWidget {
  const AdminRiderDetailPage({super.key, required this.riderId});

  final String riderId;

  @override
  ConsumerState<AdminRiderDetailPage> createState() => _AdminRiderDetailPageState();
}

class _AdminRiderDetailPageState extends ConsumerState<AdminRiderDetailPage> {
  bool _acting = false;
  final _undo = UndoRedoController();

  @override
  void initState() {
    super.initState();
    _undo.applied.addListener(_reload);
  }

  @override
  void dispose() {
    _undo.applied.removeListener(_reload);
    _undo.dispose();
    super.dispose();
  }

  void _reload() {
    ref.invalidate(_profileProvider(widget.riderId));
    ref.invalidate(_depositsProvider(widget.riderId));
  }

  /// Saves via [apply] and records [revert] for undo.
  Future<void> _edit(String label, Future<void> Function() apply, Future<void> Function() revert) => _act(() async {
    await apply();
    _undo.push(UndoEntry(label, undo: revert, redo: apply));
  });

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _act(Future<void> Function() body) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await body();
      ref.invalidate(_profileProvider(widget.riderId));
    } catch (e) {
      _snack(adminError(e));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _editVehicle(AdminRiderInfo r) async {
    final result = await showModalBottomSheet<_VehicleEdit>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _EditVehicleSheet(name: r.name, vehicleType: vehicleTypeFromJson(r.vehicleType ?? 'MOTORBIKE'), plate: r.vehiclePlateNumber),
    );
    if (result == null) return;
    final repo = ref.read(ridersRepositoryProvider);
    await _edit(
      'edit vehicle info',
      () => repo.update(r.id, name: result.name, vehicleType: result.vehicleType, vehiclePlateNumber: result.plateNumber),
      () => repo.update(
        r.id,
        name: r.name,
        vehicleType: vehicleTypeFromJson(r.vehicleType ?? 'MOTORBIKE'),
        vehiclePlateNumber: r.vehiclePlateNumber,
      ),
    );
  }

  Future<void> _editNotes(AdminRiderInfo r) async {
    final controller = TextEditingController(text: r.adminNotes ?? '');
    final notes = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Admin notes'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'Only admins see this'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (notes == null) return;
    final repo = ref.read(ridersRepositoryProvider);
    await _edit(
      'edit admin notes',
      () => repo.updateAdminFields(r.id, adminNotes: notes),
      () => repo.updateAdminFields(r.id, adminNotes: r.adminNotes ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(_profileProvider(widget.riderId));
    final name = profile.valueOrNull?.rider.name ?? 'Rider';
    return UndoRedoShortcuts(
      controller: _undo,
      child: DefaultTabController(
        length: 6,
        child: Scaffold(
          appBar: AppBar(
            title: Text(name),
            actions: [
              UndoRedoButtons(controller: _undo),
              IconButton(
                tooltip: "Print today's slip",
                icon: const Icon(LucideIcons.printer),
                onPressed: () => printTodaySlip(context, ref, widget.riderId, name),
              ),
            ],
            bottom: const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: 'Overview'),
                Tab(text: 'Orders'),
                Tab(text: 'Payouts'),
                Tab(text: 'Cash'),
                Tab(text: 'Ratings'),
                Tab(text: 'Reports'),
              ],
            ),
          ),
          body: profile.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(adminError(e)),
                  TextButton(onPressed: () => ref.invalidate(_profileProvider(widget.riderId)), child: const Text('Retry')),
                ],
              ),
            ),
            data: (p) => TabBarView(
              children: [
                _overview(context, p),
                _OrdersTab(riderId: widget.riderId),
                _PayoutsTab(riderId: widget.riderId),
                _CashTab(
                  riderId: widget.riderId,
                  money: p.money,
                  undo: _undo,
                  onChanged: () => ref.invalidate(_profileProvider(widget.riderId)),
                ),
                _RatingsTab(riderId: widget.riderId, profile: p),
                _ReportsTab(riderId: widget.riderId),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _overview(BuildContext context, AdminRiderProfile p) {
    final r = p.rider;
    final w = p.work;
    final m = p.money;
    final net = double.tryParse(m.netBalance) ?? 0;
    final title = Theme.of(context).textTheme.titleMedium;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(_profileProvider(widget.riderId).future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    const SizedBox(height: 2),
                    Text(
                      [r.phoneNumber, ?r.email, if (r.joinedAt != null) 'joined ${fmtDate(r.joinedAt)}'].join(' · '),
                      style: TextStyle(color: context.colors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              StatusPill(
                r.isActive ? humanize(r.accountStatus ?? 'ACTIVE') : 'Suspended',
                color: r.isActive && (r.accountStatus ?? 'ACTIVE') == 'ACTIVE' ? AppColors.success : AppColors.danger,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoPill(icon: LucideIcons.bike, label: humanize(r.vehicleType)),
              if (r.vehiclePlateNumber != null) _InfoPill(icon: LucideIcons.idCard, label: r.vehiclePlateNumber!),
              _InfoPill(
                icon: r.isAvailable ? LucideIcons.circleCheck : LucideIcons.circle,
                label: r.isAvailable ? 'Available' : 'Unavailable',
              ),
              _InfoPill(
                icon: r.liveLocationOn ? LucideIcons.radio : LucideIcons.mapPinOff,
                label: r.liveLocationOn ? 'Live location on' : 'Live location off',
              ),
              if (r.locationUpdatedAt != null)
                _InfoPill(icon: LucideIcons.mapPin, label: 'Seen ${fmtDate(r.locationUpdatedAt, time: true)}'),
            ],
          ),
          if (r.suspendedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'Suspended ${fmtDate(r.suspendedAt)}'
              '${r.suspensionEndsAt != null ? ' until ${fmtDate(r.suspensionEndsAt)}' : ''}'
              '${r.suspensionReason != null ? ' · ${r.suspensionReason}' : ''}',
              style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Active'),
                  subtitle: const Text('Off = suspended from taking orders'),
                  value: r.isActive,
                  onChanged: _acting
                      ? null
                      : (v) => _edit(
                          v ? 'reactivate rider' : 'suspend rider',
                          () => ref.read(ridersRepositoryProvider).update(r.id, isActive: v),
                          () => ref.read(ridersRepositoryProvider).update(r.id, isActive: !v),
                        ),
                ),
                SwitchListTile(
                  title: const Text('Can add landmarks'),
                  subtitle: const Text('Rider may suggest landmarks for review'),
                  value: r.canAddLandmarks,
                  onChanged: _acting
                      ? null
                      : (v) => _edit(
                          v ? 'allow adding landmarks' : 'block adding landmarks',
                          () => ref.read(ridersRepositoryProvider).updateAdminFields(r.id, canAddLandmarks: v),
                          () => ref.read(ridersRepositoryProvider).updateAdminFields(r.id, canAddLandmarks: !v),
                        ),
                ),
                SwitchListTile(
                  title: const Text('Can show payment QR'),
                  subtitle: const Text('Rider may show the payment QR to senders and receivers'),
                  value: r.canShowPaymentQr,
                  onChanged: _acting
                      ? null
                      : (v) => _edit(
                          v ? 'allow payment QR' : 'block payment QR',
                          () => ref.read(ridersRepositoryProvider).updateAdminFields(r.id, canShowPaymentQr: v),
                          () => ref.read(ridersRepositoryProvider).updateAdminFields(r.id, canShowPaymentQr: !v),
                        ),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.notebookPen, size: 20),
                  title: const Text('Admin notes'),
                  subtitle: Text(r.adminNotes?.isNotEmpty == true ? r.adminNotes! : 'None'),
                  trailing: const Icon(LucideIcons.pencil, size: 16),
                  onTap: () => _editNotes(r),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.bike, size: 20),
                  title: const Text('Edit name & vehicle'),
                  trailing: const Icon(LucideIcons.pencil, size: 16),
                  onTap: () => _editVehicle(r),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.badgeCheck, size: 20),
                  title: const Text('KYC documents'),
                  subtitle: const Text('Licence, blue book, citizenship, vehicle'),
                  trailing: const Icon(LucideIcons.chevronRight, size: 16),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => AdminKycDetailPage(userId: r.id)),
                  ),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.printer, size: 20),
                  title: const Text("Print today's slip"),
                  onTap: () => printTodaySlip(context, ref, r.id, r.name),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Work', style: title),
          const SizedBox(height: 8),
          _KpiGrid(
            items: [
              ('Pickups done', '${w.pickupsCompleted}'),
              ('Deliveries done', '${w.deliveriesCompleted}'),
              ('Today', '${w.todayPickups} P · ${w.todayDeliveries} D'),
              ('Active now', '${w.active}'),
              ('Pending claims', '${w.pendingClaims}'),
              ('Failed', '${w.failed}'),
              ('Cancelled', '${w.cancelled}'),
              ('Returned', '${w.returned}'),
              ('Avg. delivery', w.averageDeliveryMinutes == null ? '—' : '${w.averageDeliveryMinutes!.round()} min'),
            ],
          ),
          const SizedBox(height: 20),
          Text('Money', style: title),
          const SizedBox(height: 8),
          _KpiGrid(
            items: [
              ('Earned', _money(m.totalEarned, m.currency)),
              ('Paid out', _money(m.paidOut, m.currency)),
              ('Payouts pending', _money(m.payoutsPending, m.currency)),
              ('Unpaid earnings', '${_money(m.unpaidEarnings, m.currency)} · ${m.unpaidDeliveries}'),
              ('Cash charges', '${_money(m.cashChargesCollected, m.currency)} · ${m.cashChargeOrders}'),
              ('COD collected', '${_money(m.codCollected, m.currency)} · ${m.codOrders}'),
              ('Deposited', '${_money(m.cashDeposited, m.currency)} · ${m.cashDeposits}'),
              ('Cash due', _money(m.cashDue, m.currency)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (net >= 0 ? AppColors.success : AppColors.danger).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Net balance', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _money(m.netBalance.replaceFirst('-', ''), m.currency),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    Text(
                      net > 0 ? 'Company owes rider' : (net < 0 ? 'Rider owes company' : 'Settled'),
                      style: TextStyle(fontSize: 11.5, color: context.colors.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Rating', style: title),
          const SizedBox(height: 8),
          _RatingSummary(profile: p),
          const SizedBox(height: 20),
          Text('Current orders (${p.currentOrders.length})', style: title),
          const SizedBox(height: 4),
          if (p.currentOrders.isEmpty)
            Text('No active orders.', style: TextStyle(color: context.colors.textMuted))
          else
            for (final o in p.currentOrders)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${o.trackingNumber} · ${humanize(o.leg)}${o.awaitingApproval ? ' · awaiting approval' : ''}'),
                subtitle: Text(
                  [
                    ?o.receiverName,
                    ?o.addressLine,
                    if (o.landmark != null) 'near ${o.landmark}',
                    if (o.codAmount != null && o.codAmount != '0') 'COD ${o.codAmount}',
                    if (o.paymentMethod != null) '${humanize(o.paymentMethod)} · ${humanize(o.paymentStatus)}',
                  ].join(' · '),
                ),
                trailing: StatusPill(humanize(o.status), color: statusColor(o.status)),
                onTap: () => context.push('/admin/orders/${o.id}'),
              ),
          const SizedBox(height: 20),
          Text('Bank account', style: title),
          const SizedBox(height: 8),
          if (p.bankAccount == null)
            Text('No bank account on file yet.', style: TextStyle(color: context.colors.textMuted))
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${p.bankAccount!['bankName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  SelectableText(
                    '${p.bankAccount!['accountName'] ?? ''} · ${p.bankAccount!['accountNumber'] ?? ''}',
                    style: TextStyle(fontSize: 12.5, color: context.colors.textMuted),
                  ),
                  if (p.bankAccount!['branch'] != null)
                    Text('${p.bankAccount!['branch']}', style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Text('Landmark contributions', style: title),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in const ['PENDING', 'APPROVED', 'REJECTED'])
                StatusPill('${humanize(s)}: ${p.landmarks[s] ?? 0}', color: statusColor(s)),
            ],
          ),
          const SizedBox(height: 20),
          Text('Reports against rider', style: title),
          const SizedBox(height: 4),
          Text('${p.reportsTotal} total · ${p.reportsOpen} open', style: TextStyle(color: context.colors.textMuted)),
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.items});

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final perRow = width >= 900 ? 4 : (width >= 600 ? 3 : 2);
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - (perRow - 1) * 8) / perRow;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value) in items)
              Container(
                width: w,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.colors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(label, style: TextStyle(fontSize: 11.5, color: context.colors.textMuted)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RatingSummary extends StatelessWidget {
  const _RatingSummary({required this.profile});

  final AdminRiderProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final maxCount = p.ratingDistribution.values.fold<int>(0, (a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Column(
            children: [
              Text(
                p.ratingAverage == null ? '—' : p.ratingAverage!.toStringAsFixed(1),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
              ),
              const Text('★★★★★', style: TextStyle(color: Colors.amber)),
              Text('${p.ratingCount} ratings', style: TextStyle(fontSize: 11.5, color: context.colors.textMuted)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            children: [
              for (final star in const ['5', '4', '3', '2', '1'])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(width: 22, child: Text('$star★', style: const TextStyle(fontSize: 12))),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: maxCount == 0 ? 0 : (p.ratingDistribution[star] ?? 0) / maxCount,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          color: Colors.amber,
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text('${p.ratingDistribution[star] ?? 0}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- tabs

class _OrdersTab extends ConsumerWidget {
  const _OrdersTab({required this.riderId});

  final String riderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminDataTable<Order>(
      fetch: (q) => ref.read(adminListsRepositoryProvider).list('/orders', {...q, 'role': 'all', 'riderId': riderId}, Order.fromJson),
      searchHint: 'Tracking #, name or phone',
      initialSortBy: 'createdAt',
      quickFilters: const [
        AdminQuickFilter('All', {'statuses': null}),
        AdminQuickFilter('Active', {'statuses': 'CONFIRMED,PICKED_UP,IN_TRANSIT,AT_WAREHOUSE,OUT_FOR_DELIVERY'}),
        AdminQuickFilter('Delivered', {'statuses': 'DELIVERED,DELIVERED_PENDING_VERIFICATION'}),
        AdminQuickFilter('Failed / returned', {'statuses': 'FAILED_DELIVERY,RETURNED,CANCELLED'}),
      ],
      filterFields: adminOrderFilterFields.where((f) => !f.key.toLowerCase().contains('rider') && f.key != 'unassigned').toList(),
      onRowTap: (o) => context.push('/admin/orders/${o.id}'),
      compactTitle: (o) => '${o.trackingNumber} · ${o.receiverName}',
      compactSubtitle: (o) => [
        if (o.pickupRider?.id == riderId) 'Pickup',
        if (o.deliveryRider?.id == riderId) 'Delivery',
        '${o.currency} ${o.amount}',
        fmtDate(o.createdAt),
      ].join(' · '),
      compactTrailing: orderStatusPill,
      columns: adminOrderColumns(),
    );
  }
}

class _PayoutsTab extends ConsumerWidget {
  const _PayoutsTab({required this.riderId});

  final String riderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminDataTable<Payout>(
      fetch: (q) => ref.read(payoutsRepositoryProvider).query({...q, 'riderId': riderId}),
      showSearch: true,
      searchHint: 'Reference',
      initialSortBy: 'createdAt',
      quickFilters: const [
        AdminQuickFilter('All', {'status': null}),
        AdminQuickFilter('Pending', {'status': 'PENDING'}),
        AdminQuickFilter('Paid', {'status': 'PAID'}),
        AdminQuickFilter('Failed', {'status': 'FAILED'}),
      ],
      filterFields: payoutFilterFields,
      onRowTap: (p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminPayoutDetailPage(payoutId: p.id))),
      compactTitle: (p) => '${p.amount} ${p.currency}',
      compactSubtitle: (p) =>
          '${p.orders.length} order(s) · ${fmtDate(p.createdAt)}${p.referenceNote != null ? ' · ${p.referenceNote}' : ''}',
      compactTrailing: payoutStatusPill,
      columns: payoutColumns(showRider: false),
    );
  }
}

class _CashTab extends ConsumerWidget {
  const _CashTab({required this.riderId, required this.money, required this.onChanged, required this.undo});

  final UndoRedoController undo;

  final String riderId;
  final AdminRiderMoney money;
  final VoidCallback onChanged;

  Future<void> _record(BuildContext context, WidgetRef ref) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: const Text('Record cash deposit'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Amount (${money.currency})', helperText: 'Cash due: ${money.cashDue}'),
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.calendar, size: 16),
                label: Text(DateFormat('MMM d, y').format(date)),
                onPressed: () async {
                  final picked = await showDatePicker(context: d, initialDate: date, firstDate: DateTime(2023), lastDate: DateTime.now());
                  if (picked != null) setState(() => date = picked);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Record')),
          ],
        ),
      ),
    );
    final value = double.tryParse(amount.text.trim());
    if (ok != true || value == null || value <= 0) return;
    try {
      final now = DateTime.now();
      final at = DateUtils.isSameDay(date, now) ? now : DateTime(date.year, date.month, date.day, 12);
      final repo = ref.read(adminRiderProfileRepositoryProvider);
      final noteText = note.text.trim();
      var id = await repo.recordCashDeposit(riderId, amount: value, note: noteText, depositedAt: at);
      undo.push(
        UndoEntry(
          'record deposit ${money.currency} $value',
          undo: () => repo.deleteCashDeposit(riderId, id),
          redo: () async => id = await repo.recordCashDeposit(riderId, amount: value, note: noteText, depositedAt: at),
        ),
      );
      ref.invalidate(_depositsProvider(riderId));
      onChanged();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, AdminCashDeposit d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete deposit?'),
        content: Text('${d.currency} ${d.amount} on ${fmtDate(d.depositedAt)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final repo = ref.read(adminRiderProfileRepositoryProvider);
      await repo.deleteCashDeposit(riderId, d.id);
      var id = d.id;
      final amount = double.tryParse(d.amount) ?? 0;
      undo.push(
        UndoEntry(
          'delete deposit ${d.currency} ${d.amount}',
          undo: () async => id = await repo.recordCashDeposit(riderId, amount: amount, note: d.note, depositedAt: d.depositedAt),
          redo: () => repo.deleteCashDeposit(riderId, id),
        ),
      );
      ref.invalidate(_depositsProvider(riderId));
      onChanged();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deposits = ref.watch(_depositsProvider(riderId));
    final m = money;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(_depositsProvider(riderId).future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _KpiGrid(
            items: [
              ('Cash charges collected', _money(m.cashChargesCollected, m.currency)),
              ('COD collected', _money(m.codCollected, m.currency)),
              ('Deposited', _money(m.cashDeposited, m.currency)),
              ('Cash due', _money(m.cashDue, m.currency)),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _record(context, ref),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Record cash deposit'),
          ),
          const SizedBox(height: 12),
          deposits.when(
            loading: () => const Center(
              child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text(adminError(e)),
            data: (list) => list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text('No deposits yet.', style: TextStyle(color: context.colors.textMuted)),
                    ),
                  )
                : Column(
                    children: [
                      for (final d in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(LucideIcons.banknote),
                          title: Text(_money(d.amount, d.currency)),
                          subtitle: Text(
                            [
                              fmtDate(d.depositedAt, time: true),
                              if (d.receivedBy != null) 'received by ${d.receivedBy}',
                              ?d.note,
                            ].join(' · '),
                          ),
                          trailing: IconButton(icon: const Icon(LucideIcons.trash2, size: 18), onPressed: () => _delete(context, ref, d)),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _RatingsTab extends ConsumerStatefulWidget {
  const _RatingsTab({required this.riderId, required this.profile});

  final String riderId;
  final AdminRiderProfile profile;

  @override
  ConsumerState<_RatingsTab> createState() => _RatingsTabState();
}

class _RatingsTabState extends ConsumerState<_RatingsTab> {
  final _table = AdminTableController();

  Future<void> _toggle(AdminRiderRating r) async {
    try {
      await ref.read(adminRiderProfileRepositoryProvider).setRatingHidden(widget.riderId, r.id, !r.isHidden);
      _table.refresh();
      ref.invalidate(_profileProvider(widget.riderId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  String _stars(AdminRiderRating r) => '${'★' * r.stars}${'☆' * (5 - r.stars).clamp(0, 5)}';

  @override
  Widget build(BuildContext context) {
    return AdminDataTable<AdminRiderRating>(
      controller: _table,
      fetch: (q) {
        final params = {...q}
          ..remove('sortBy')
          ..remove('sortDir')
          ..remove('q');
        return ref.read(adminRiderProfileRepositoryProvider).ratings(widget.riderId, params);
      },
      showSearch: false,
      header: Padding(
        padding: const EdgeInsets.all(16),
        child: _RatingSummary(profile: widget.profile),
      ),
      initialFilters: const {'includeHidden': 'true'},
      quickFilters: [
        const AdminQuickFilter('All', {'stars': null}),
        for (final s in const ['5', '4', '3', '2', '1']) AdminQuickFilter('$s★', {'stars': s}),
      ],
      filterFields: const [AdminFilterField.boolean('includeHidden', 'Hidden ratings', yes: 'Include', no: 'Exclude')],
      compactTitle: (r) => '${_stars(r)}  ${r.raterName ?? ''}',
      compactSubtitle: (r) => [
        if (r.comment?.isNotEmpty ?? false) '"${r.comment}"',
        humanize(r.leg),
        ?r.trackingNumber,
        fmtDate(r.createdAt),
        if (r.isHidden) 'HIDDEN',
      ].join(' · '),
      compactTrailing: (context, r) => const SizedBox.shrink(),
      onRowTap: (r) {
        if (r.orderId != null) context.push('/admin/orders/${r.orderId}');
      },
      rowActions: (context, r) => IconButton(
        tooltip: r.isHidden ? 'Unhide' : 'Hide',
        icon: Icon(r.isHidden ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
        onPressed: () => _toggle(r),
      ),
      columns: [
        AdminColumn('Stars', text: _stars),
        AdminColumn('Comment', text: (r) => r.comment ?? '—', maxWidth: 300),
        AdminColumn('By', text: (r) => r.raterName ?? '—'),
        AdminColumn('Leg', text: (r) => humanize(r.leg)),
        AdminColumn('Order', text: (r) => r.trackingNumber ?? '—'),
        AdminColumn('Date', text: (r) => fmtDate(r.createdAt)),
        AdminColumn('Visible', text: (r) => r.isHidden ? 'Hidden' : 'Shown'),
      ],
    );
  }
}

class _ReportsTab extends ConsumerStatefulWidget {
  const _ReportsTab({required this.riderId});

  final String riderId;

  @override
  ConsumerState<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends ConsumerState<_ReportsTab> {
  final _table = AdminTableController();

  @override
  Widget build(BuildContext context) {
    return AdminDataTable<UserReport>(
      controller: _table,
      fetch: (q) => ref.read(adminListsRepositoryProvider).list('/reports', {...q, 'reportedUserId': widget.riderId}, UserReport.fromJson),
      searchHint: 'Details, reporter or tracking #',
      initialSortBy: 'createdAt',
      quickFilters: const [
        AdminQuickFilter('All', {'status': null}),
        AdminQuickFilter('Open', {'status': 'OPEN'}),
        AdminQuickFilter('In review', {'status': 'IN_REVIEW'}),
        AdminQuickFilter('Resolved', {'status': 'RESOLVED'}),
      ],
      filterFields: reportFilterFields,
      onRowTap: (r) => showReportSheet(context, r, _table.refresh),
      compactTitle: (r) => '${reportReasons[r.reason] ?? r.reason} · ${r.targetType}',
      compactSubtitle: (r) => '${r.details} · ${fmtDate(r.createdAt)}',
      compactTrailing: reportStatusPill,
      columns: reportColumns(),
    );
  }
}

// ---------------------------------------------------------------- edit sheet

class _VehicleEdit {
  const _VehicleEdit({required this.name, required this.vehicleType, this.plateNumber});

  final String name;
  final VehicleType vehicleType;
  final String? plateNumber;
}

class _EditVehicleSheet extends StatefulWidget {
  const _EditVehicleSheet({required this.name, required this.vehicleType, this.plate});

  final String name;
  final VehicleType vehicleType;
  final String? plate;

  @override
  State<_EditVehicleSheet> createState() => _EditVehicleSheetState();
}

class _EditVehicleSheetState extends State<_EditVehicleSheet> {
  late final _nameController = TextEditingController(text: widget.name);
  late final _plateController = TextEditingController(text: widget.plate);
  late VehicleType _vehicleType = widget.vehicleType;

  @override
  void dispose() {
    _nameController.dispose();
    _plateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(left: 20, right: 20, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHeader(title: 'Edit vehicle info'),
            const SizedBox(height: 12),
            AppTextField(controller: _nameController, label: 'Name', onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: context.colors.cardAlt, borderRadius: BorderRadius.circular(14)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<VehicleType>(
                  value: _vehicleType,
                  isExpanded: true,
                  items: [for (final type in VehicleType.values) DropdownMenuItem(value: type, child: Text(vehicleTypeLabel(type)))],
                  onChanged: (value) {
                    if (value != null) setState(() => _vehicleType = value);
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(controller: _plateController, label: 'Plate number'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _nameController.text.trim().isEmpty
                    ? null
                    : () => Navigator.of(context).pop(
                        _VehicleEdit(
                          name: _nameController.text.trim(),
                          vehicleType: _vehicleType,
                          plateNumber: _plateController.text.trim().isEmpty ? null : _plateController.text.trim(),
                        ),
                      ),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: context.colors.cardAlt, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: context.colors.text),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
