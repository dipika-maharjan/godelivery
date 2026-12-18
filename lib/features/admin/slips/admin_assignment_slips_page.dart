import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_rider_profile_repository.dart';
import '../../../models/rider.dart';
import '../widgets/admin_data_table.dart';
import '../widgets/admin_files.dart';

Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

/// Admin: per-rider pickup/delivery slips for a day or range, with totals to
/// collect; print/share as PDF.
class AdminAssignmentSlipsPage extends ConsumerStatefulWidget {
  const AdminAssignmentSlipsPage({super.key});

  @override
  ConsumerState<AdminAssignmentSlipsPage> createState() => _AdminAssignmentSlipsPageState();
}

class _AdminAssignmentSlipsPageState extends ConsumerState<AdminAssignmentSlipsPage> {
  final _fmt = DateFormat('yyyy-MM-dd');
  late DateTimeRange _range = DateTimeRange(start: DateUtils.dateOnly(DateTime.now()), end: DateUtils.dateOnly(DateTime.now()));
  List<Rider> _riders = const [];
  String? _leg;
  bool _includeCompleted = false;
  Map<String, dynamic>? _data;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _from => _fmt.format(_range.start);
  String get _to => _fmt.format(_range.end);

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await ref
          .read(adminRiderProfileRepositoryProvider)
          .slips(riderIds: _riders.map((r) => r.id).toList(), from: _from, to: _to, leg: _leg, includeCompleted: _includeCompleted);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _pdf() {
    final name = _riders.length == 1 ? '-${_riders.first.name.replaceAll(' ', '_')}' : '';
    openPdf(
      context,
      title: 'Assignment slips',
      fileName: 'slips-$_from${_from == _to ? '' : '_$_to'}$name.pdf',
      load: () => ref
          .read(adminRiderProfileRepositoryProvider)
          .slipsPdf(riderIds: _riders.map((r) => r.id).toList(), from: _from, to: _to, leg: _leg, includeCompleted: _includeCompleted),
    );
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _range,
    );
    if (picked == null) return;
    setState(() => _range = picked);
    _load();
  }

  Future<void> _pickRiders() async {
    final picked = await pickRiders(context, initial: _riders.map((r) => r.id).toList());
    if (picked == null) return;
    setState(() => _riders = picked);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final slips = [for (final s in (_data?['slips'] as List? ?? const [])) _m(s)];
    final sameDay = DateUtils.isSameDay(_range.start, _range.end);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Assignment slips'),
        actions: [IconButton(tooltip: 'Print / share PDF', onPressed: slips.isEmpty ? null : _pdf, icon: const Icon(LucideIcons.printer))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(
                    sameDay
                        ? DateFormat('EEE, MMM d').format(_range.start)
                        : '${DateFormat('MMM d').format(_range.start)} – ${DateFormat('MMM d').format(_range.end)}',
                  ),
                  onPressed: _pickDates,
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.bike, size: 16),
                  label: Text(
                    _riders.isEmpty ? 'All riders with work' : (_riders.length == 1 ? _riders.first.name : '${_riders.length} riders'),
                  ),
                  onPressed: _pickRiders,
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: '', label: Text('Both')),
                    ButtonSegment(value: 'PICKUP', label: Text('Pickups')),
                    ButtonSegment(value: 'DELIVERY', label: Text('Deliveries')),
                  ],
                  selected: {_leg ?? ''},
                  onSelectionChanged: (s) {
                    setState(() => _leg = s.first.isEmpty ? null : s.first);
                    _load();
                  },
                ),
                FilterChip(
                  label: const Text('Include completed'),
                  selected: _includeCompleted,
                  onSelected: (v) {
                    setState(() => _includeCompleted = v);
                    _load();
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
            if (!_loading && _error == null && slips.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text('No assigned work for these filters.', style: TextStyle(color: context.colors.textMuted)),
                ),
              ),
            for (final s in slips) _SlipCard(slip: s),
            if (slips.isNotEmpty) ...[
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _pdf, icon: const Icon(LucideIcons.printer, size: 18), label: const Text('Print / share PDF')),
            ],
          ],
        ),
      ),
    );
  }
}

class _SlipCard extends StatelessWidget {
  const _SlipCard({required this.slip});

  final Map<String, dynamic> slip;

  @override
  Widget build(BuildContext context) {
    final rider = _m(slip['rider']);
    final totals = _m(slip['totals']);
    final items = [for (final i in (slip['items'] as List? ?? const [])) _m(i)];
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colors.border),
      ),
      child: ExpansionTile(
        initiallyExpanded: true,
        shape: const Border(),
        title: Text('${rider['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          [
            '${rider['phoneNumber'] ?? ''}',
            if (rider['vehiclePlateNumber'] != null) '${rider['vehiclePlateNumber']}',
            '${slip['pickups'] ?? 0} pickups · ${slip['deliveries'] ?? 0} deliveries',
          ].join(' · '),
          style: TextStyle(fontSize: 12, color: context.colors.textMuted),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _Total('Delivery charges', '${totals['collectDeliveryCharge'] ?? 0}'),
                _Total('COD', '${totals['collectCod'] ?? 0}'),
                _Total('Collect total', '${totals['collectTotal'] ?? 0}', bold: true),
              ],
            ),
          ),
          const Divider(),
          for (final i in items)
            ListTile(
              dense: true,
              leading: StatusPill(i['leg'] == 'PICKUP' ? 'P' : 'D', color: i['leg'] == 'PICKUP' ? Colors.indigo : Colors.teal),
              title: Text('${i['trackingNumber']} · ${i['contactName'] ?? ''}${i['shopName'] != null ? ' (${i['shopName']})' : ''}'),
              subtitle: Text(
                [
                  '${i['contactPhone'] ?? ''}',
                  '${i['addressLine'] ?? ''}',
                  if (i['landmark'] != null) 'near ${i['landmark']}',
                  if (i['timeWindow'] != null) '${i['timeWindow']}',
                  '${i['packages'] ?? 0} pkg',
                  if (i['remarks'] != null) '${i['remarks']}',
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${i['currency'] ?? ''} ${i['collectTotal'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(humanize(i['status'] as String?), style: const TextStyle(fontSize: 11)),
                ],
              ),
              onTap: () => context.push('/admin/orders/${i['orderId']}'),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: 15)),
          Text(label, style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
        ],
      ),
    );
  }
}
