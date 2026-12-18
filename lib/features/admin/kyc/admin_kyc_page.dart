import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/admin_access_repository.dart';
import '../../../data/kyc_repository.dart';
import '../../../models/kyc.dart';
import '../../kyc/kyc_widgets.dart';
import 'admin_kyc_detail_page.dart';
import 'kyc_order_rule_sheet.dart';
import 'kyc_settings_page.dart';

/// Admin KYC review list: status filter with counts, search, multi-select
/// bulk verify / reject / order rule.
class AdminKycPage extends ConsumerStatefulWidget {
  const AdminKycPage({super.key});

  @override
  ConsumerState<AdminKycPage> createState() => _AdminKycPageState();
}

class _AdminKycPageState extends ConsumerState<AdminKycPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String? _status = 'PENDING';

  /// null = all, CUSTOMER or RIDER.
  String? _role;
  final List<Kyc> _items = [];
  Map<String, int> _counts = const {};
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  bool _loading = false;
  String? _error;
  final Set<String> _selected = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(kycRepositoryProvider).list(status: _status, role: _role, q: _search.text.trim(), page: reset ? 1 : _page + 1);
      if (!mounted) return;
      setState(() {
        if (reset) {
          _items.clear();
          _selected.clear();
        }
        _items.addAll(page.data);
        _counts = page.statusCounts;
        _page = page.page;
        _totalPages = page.totalPages;
        _total = page.total;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'Could not load KYC records.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<String?> _askReason(String title) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLines: 3, decoration: const InputDecoration(labelText: 'Reason (shown to the customer)')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(c.text.trim()), child: const Text('Reject')),
        ],
      ),
    );
    c.dispose();
    return r;
  }

  Future<void> _bulk(String action) async {
    String? reason;
    if (action == 'REJECT') {
      reason = await _askReason('Reject ${_selected.length} selected');
      if (reason == null || reason.isEmpty) return;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(action == 'VERIFY' ? 'Verify ${_selected.length} selected?' : 'Reset ${_selected.length} selected?'),
          content: Text(action == 'VERIFY' ? 'They will be marked verified.' : 'Their KYC status goes back to not submitted.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Confirm')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      final r = await ref.read(kycRepositoryProvider).bulkStatus(_selected.toList(), action, reason: reason);
      final failed = r['failed'];
      final failedCount = failed is List ? failed.length : (failed is num ? failed.toInt() : 0);
      _snack('Updated ${r['updated'] ?? 0}${failedCount > 0 ? ', $failedCount failed' : ''}.');
      await _load(reset: true);
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Bulk update failed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bulkRule() async {
    final rule = await showKycOrderRuleSheet(context, title: 'Order rule for ${_selected.length} selected');
    if (rule == null) return;
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(kycRepositoryProvider)
          .bulkOrderRule(_selected.toList(), mode: rule.mode, limit: rule.limit, period: rule.period);
      _snack('Updated ${r['updated'] ?? 0}.');
      await _load(reset: true);
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Could not update the order rule.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(adminAccessProvider).value;
    final canUpdate = access == null || access.can('kyc:update');
    final allCount = _counts.values.fold<int>(0, (a, b) => a + b);
    final selecting = _selected.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(selecting ? '${_selected.length} selected' : 'KYC verification'),
        leading: selecting ? IconButton(icon: const Icon(LucideIcons.x), onPressed: () => setState(_selected.clear)) : null,
        actions: [
          if (selecting)
            IconButton(
              tooltip: 'Select all loaded',
              icon: const Icon(LucideIcons.listChecks),
              onPressed: () => setState(() => _selected.addAll(_items.map((e) => e.userId))),
            )
          else if (canUpdate)
            IconButton(
              tooltip: 'Global order rule',
              icon: const Icon(LucideIcons.settings2),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KycSettingsPage())),
            ),
        ],
      ),
      bottomNavigationBar: selecting && canUpdate
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton(onPressed: _busy ? null : () => _bulk('VERIFY'), child: const Text('Verify')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _bulk('REJECT'),
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton(onPressed: _busy ? null : _bulkRule, child: const Text('Order rule'))),
                    PopupMenuButton<String>(
                      enabled: !_busy,
                      onSelected: _bulk,
                      itemBuilder: (_) => const [PopupMenuItem(value: 'RESET', child: Text('Reset to not submitted'))],
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: 'Search name, phone, PAN/VAT, licence, plate…',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () => _load(reset: true));
              },
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final (r, label) in const [(null, 'All'), ('CUSTOMER', 'Customers'), ('RIDER', 'Riders')])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _role == r,
                      onSelected: (_) {
                        setState(() => _role = r);
                        _load(reset: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final s in [null, ...kycStatuses])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text('${s == null ? 'All' : kycStatusLabel(s)} (${s == null ? allCount : (_counts[s] ?? 0)})'),
                      selected: _status == s,
                      onSelected: (_) {
                        setState(() => _status = s);
                        _load(reset: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: _error != null && _items.isEmpty
                  ? ListView(children: [Padding(padding: const EdgeInsets.all(32), child: Text(_error!, textAlign: TextAlign.center))])
                  : _items.isEmpty && !_loading
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text('No KYC records.', textAlign: TextAlign.center, style: TextStyle(color: context.colors.textMuted)),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: _items.length + 1,
                      separatorBuilder: (_, _) => Divider(height: 1, color: context.colors.border),
                      itemBuilder: (context, i) {
                        if (i == _items.length) {
                          if (_loading) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                          if (_page < _totalPages) {
                            return TextButton(onPressed: () => _load(), child: Text('Load more (${_items.length} of $_total)'));
                          }
                          return const SizedBox(height: 24);
                        }
                        final k = _items[i];
                        final selected = _selected.contains(k.userId);
                        void toggle() => setState(() => selected ? _selected.remove(k.userId) : _selected.add(k.userId));
                        return ListTile(
                          selected: selected,
                          leading: canUpdate && selecting ? Checkbox(value: selected, onChanged: (_) => toggle()) : _Avatar(kyc: k),
                          title: Text(k.legalName?.isNotEmpty == true ? k.legalName! : k.user.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            [
                              k.user.phoneNumber,
                              if (k.businessName?.isNotEmpty == true) k.businessName! else if (k.user.shopName != null) k.user.shopName!,
                              if (k.isRider) 'Rider',
                              if (k.isRider && (k.vehicle?.plateNumber?.isNotEmpty ?? false)) k.vehicle!.plateNumber!,
                              if (k.isRider && (k.licenseNumber?.isNotEmpty ?? false)) 'Lic ${k.licenseNumber}',
                              if (k.taxIdType != null && k.taxIdNumber != null) '${k.taxIdType} ${k.taxIdNumber}',
                              if (k.orderRule?.isOverride == true) 'Rule: ${kycOrderModeLabel(k.orderRule!.mode)}',
                              formatDateTime(k.submittedAt ?? k.updatedAt),
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                          ),
                          trailing: KycStatusChip(status: k.status),
                          onLongPress: canUpdate ? toggle : null,
                          onTap: selecting
                              ? toggle
                              : () async {
                                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminKycDetailPage(userId: k.userId)));
                                  _load(reset: true);
                                },
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.kyc});

  final Kyc kyc;

  @override
  Widget build(BuildContext context) {
    final url = kyc.profileImageUrl;
    return CircleAvatar(
      backgroundColor: context.colors.cardAlt,
      backgroundImage: url != null ? NetworkImage(url) : null,
      child: url == null ? Text(kyc.user.name.isNotEmpty ? kyc.user.name[0].toUpperCase() : '?') : null,
    );
  }
}
