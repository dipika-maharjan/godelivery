import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/rider_self_repository.dart';
import '../../../widgets/pdf_viewer_page.dart';
import '../order_leg.dart';

/// The rider's assignment slip for a day: pickups and deliveries with the
/// cash to collect at each stop, plus print/share of the server's PDF.
class MySlipPage extends ConsumerStatefulWidget {
  const MySlipPage({super.key});

  @override
  ConsumerState<MySlipPage> createState() => _MySlipPageState();
}

class _MySlipPageState extends ConsumerState<MySlipPage> {
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _includeCompleted = true;
  late Future<List<RiderSlip>> _future = _load();
  bool _sharing = false;

  Future<List<RiderSlip>> _load() => ref
      .read(riderSelfRepositoryProvider)
      .slips(from: _date, to: _date, includeCompleted: _includeCompleted);

  void _reload() => setState(() => _future = _load());

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked == null) return;
    _date = DateUtils.dateOnly(picked);
    _reload();
  }

  String get _fileName => 'assignment-slip-${slipDate(_date)}.pdf';

  Future<void> _print() async {
    try {
      final bytes = await ref
          .read(riderSelfRepositoryProvider)
          .slipsPdf(from: _date, to: _date, includeCompleted: _includeCompleted);
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: _fileName);
    } catch (e) {
      _error(e);
    }
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final bytes = await ref
          .read(riderSelfRepositoryProvider)
          .slipsPdf(from: _date, to: _date, includeCompleted: _includeCompleted);
      await Printing.sharePdf(bytes: bytes, filename: _fileName);
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _view() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfViewerPage(
          title: 'Assignment slip',
          fileName: _fileName,
          loadBytes: () => ref
              .read(riderSelfRepositoryProvider)
              .slipsPdf(from: _date, to: _date, includeCompleted: _includeCompleted),
        ),
      ),
    );
  }

  void _error(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e is ApiException ? e.message : 'Could not load the PDF.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isToday = DateUtils.isSameDay(_date, DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('My slip'),
        actions: [
          IconButton(tooltip: 'View PDF', onPressed: _view, icon: const Icon(LucideIcons.fileText)),
          IconButton(tooltip: 'Print', onPressed: _print, icon: const Icon(LucideIcons.printer)),
          IconButton(
            tooltip: 'Share PDF',
            onPressed: _sharing ? null : _share,
            icon: const Icon(LucideIcons.share2),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _reload();
          await _future;
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(LucideIcons.calendar, size: 16),
                    label: Text(
                      isToday ? 'Today · ${DateFormat('MMM d').format(_date)}' : DateFormat('EEE, MMM d, y').format(_date),
                    ),
                  ),
                ),
                if (!isToday) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      _date = DateUtils.dateOnly(DateTime.now());
                      _reload();
                    },
                    child: const Text('Today'),
                  ),
                ],
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _includeCompleted,
              onChanged: (v) {
                _includeCompleted = v;
                _reload();
              },
              title: const Text('Include completed stops', style: TextStyle(fontSize: 13.5)),
            ),
            FutureBuilder<List<RiderSlip>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  final e = snap.error;
                  return Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Center(child: Text(e is ApiException ? e.message : 'Something went wrong.')),
                  );
                }
                final slips = snap.data ?? const [];
                final items = [for (final s in slips) ...s.items];
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Center(
                      child: Text('No assigned stops for this day.', style: TextStyle(color: context.colors.textMuted)),
                    ),
                  );
                }
                final charge = slips.fold<double>(0, (s, x) => s + x.collectDeliveryCharge);
                final cod = slips.fold<double>(0, (s, x) => s + x.collectCod);
                final total = slips.fold<double>(0, (s, x) => s + x.collectTotal);
                final currency = items.first.currency;
                final pickups = items.where((i) => i.leg == 'PICKUP').toList();
                final deliveries = items.where((i) => i.leg != 'PICKUP').toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TotalsCard(currency: currency, charge: charge, cod: cod, total: total, pickups: pickups.length, deliveries: deliveries.length),
                    if (pickups.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text('Pickups (${pickups.length})', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      for (final i in pickups) _SlipItemTile(item: i),
                    ],
                    if (deliveries.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text('Deliveries (${deliveries.length})', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      for (final i in deliveries) _SlipItemTile(item: i),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({
    required this.currency,
    required this.charge,
    required this.cod,
    required this.total,
    required this.pickups,
    required this.deliveries,
  });

  final String currency;
  final double charge;
  final double cod;
  final double total;
  final int pickups;
  final int deliveries;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, double v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
          Text(
            '$currency ${formatMoney(v)}',
            style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 17 : 14),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$pickups pickups · $deliveries deliveries', style: TextStyle(color: context.colors.textMuted, fontSize: 12.5)),
          const SizedBox(height: 8),
          row('Delivery charges (cash)', charge),
          row('COD to collect', cod),
          const Divider(),
          row('Total cash to collect', total, bold: true),
        ],
      ),
    );
  }
}

class _SlipItemTile extends StatelessWidget {
  const _SlipItemTile({required this.item});

  final SlipItem item;

  @override
  Widget build(BuildContext context) {
    final i = item;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(i.trackingNumber, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Text(
                i.status.replaceAll('_', ' ').toLowerCase(),
                style: TextStyle(fontSize: 11.5, color: context.colors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [i.contactName, i.contactPhone].whereType<String>().join(' · '),
            style: const TextStyle(fontSize: 13),
          ),
          Text(i.addressLine, style: TextStyle(fontSize: 12.5, color: context.colors.textMuted)),
          if (i.landmark != null && i.landmark!.isNotEmpty)
            Text('Landmark: ${i.landmark}', style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
          if (i.timeWindow != null)
            Text('Window: ${i.timeWindow}', style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
          if (i.packages != null && i.packages!.isNotEmpty)
            Text(i.packages!, style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
          const SizedBox(height: 6),
          Text(
            i.collectTotal > 0
                ? 'Collect ${i.currency} ${formatMoney(i.collectTotal)}'
                      ' (${[if (i.collectDeliveryCharge > 0) 'charge ${formatMoney(i.collectDeliveryCharge)}', if (i.collectCod > 0) 'COD ${formatMoney(i.collectCod)}'].join(' + ')})'
                : 'No cash here · ${i.payer == 'SENDER' ? 'sender' : 'receiver'} pays ${formatMoney(i.deliveryCharge)} by ${i.paymentMethod.replaceAll('_', ' ').toLowerCase()}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: i.collectTotal > 0 ? AppColors.danger : context.colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
