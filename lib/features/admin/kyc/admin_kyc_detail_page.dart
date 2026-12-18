import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/admin_access_repository.dart';
import '../../../data/kyc_repository.dart';
import '../../../models/kyc.dart';
import '../../../models/rider.dart';
import '../../kyc/kyc_widgets.dart';
import 'kyc_order_rule_sheet.dart';

/// One customer's or rider's KYC: review images, edit on their behalf, verify/reject,
/// notes and per-user order rule.
class AdminKycDetailPage extends ConsumerWidget {
  const AdminKycDetailPage({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kyc = ref.watch(adminKycProvider(userId));
    final access = ref.watch(adminAccessProvider).value;
    final canUpdate = access == null || access.can('kyc:update');
    return Scaffold(
      appBar: AppBar(
        title: const Text('KYC'),
        actions: [
          if (canUpdate && kyc.hasValue)
            PopupMenuButton<String>(
              tooltip: 'Set status',
              onSelected: (s) => _run(context, ref, () => ref.read(kycRepositoryProvider).updateForUser(userId, {'status': s}), 'Status updated.'),
              itemBuilder: (_) => [for (final s in kycStatuses) PopupMenuItem(value: s, child: Text('Set ${kycStatusLabel(s).toLowerCase()}'))],
            ),
        ],
      ),
      body: kyc.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e is ApiException ? e.message : 'Could not load KYC.')),
        data: (k) => RefreshIndicator(
          onRefresh: () => ref.refresh(adminKycProvider(userId).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              _Header(kyc: k),
              const SizedBox(height: 12),
              if (canUpdate) ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: k.status == 'VERIFIED'
                            ? null
                            : () => _run(context, ref, () => ref.read(kycRepositoryProvider).verify(userId), 'Verified.'),
                        icon: const Icon(LucideIcons.badgeCheck, size: 16),
                        label: const Text('Verify'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        onPressed: () async {
                          final reason = await _askText(context, 'Reject KYC', 'Reason (shown to the customer)', k.rejectionReason, 'Reject');
                          if (reason == null || reason.isEmpty || !context.mounted) return;
                          await _run(context, ref, () => ref.read(kycRepositoryProvider).reject(userId, reason), 'Rejected.');
                        },
                        icon: const Icon(LucideIcons.ban, size: 16),
                        label: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              _RuleCard(kyc: k, canUpdate: canUpdate),
              const SizedBox(height: 12),
              _NotesCard(kyc: k, canUpdate: canUpdate),
              const SizedBox(height: 20),
              Text('Details', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              KycEditForm(
                key: ValueKey('${k.status}-${k.updatedAt}'),
                kyc: k,
                allowSubmit: false,
                readOnly: !canUpdate,
                onSave: (body, _) async {
                  await ref.read(kycRepositoryProvider).updateForUser(userId, body);
                  ref.invalidate(adminKycProvider(userId));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved.')));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _run(BuildContext context, WidgetRef ref, Future<Object?> Function() action, String done) async {
    try {
      await action();
      ref.invalidate(adminKycProvider(userId));
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Something went wrong.')));
      }
    }
  }
}

Future<String?> _askText(BuildContext context, String title, String label, String? initial, String action) async {
  final c = TextEditingController(text: initial ?? '');
  final r = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLines: 4, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(context).pop(c.text.trim()), child: Text(action)),
      ],
    ),
  );
  c.dispose();
  return r;
}

class _Header extends StatelessWidget {
  const _Header({required this.kyc});

  final Kyc kyc;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.colors.textMuted, fontSize: 12.5);
    final u = kyc.user;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              KycStatusChip(status: kyc.status),
            ],
          ),
          const SizedBox(height: 4),
          Text([u.phoneNumber, ?u.email, ?u.shopName].join(' · '), style: muted),
          if (kyc.isRider) ...[
            const SizedBox(height: 4),
            Text(
              [
                'Rider',
                if (kyc.vehicle != null) vehicleTypeLabel(vehicleTypeFromJson(kyc.vehicle!.type)),
                if (kyc.vehicle?.plateNumber?.isNotEmpty ?? false) kyc.vehicle!.plateNumber!,
                if (kyc.licenseNumber?.isNotEmpty ?? false) 'Licence ${kyc.licenseNumber}',
                '${kyc.documents.length} document${kyc.documents.length == 1 ? '' : 's'}',
              ].join(' · '),
              style: muted,
            ),
          ],
          if (kyc.status == 'REJECTED' && (kyc.rejectionReason?.isNotEmpty ?? false)) ...[
            const SizedBox(height: 8),
            Text('Rejected: ${kyc.rejectionReason}', style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ],
          const SizedBox(height: 8),
          if (kyc.submittedAt != null) Text('Submitted ${formatDateTime(kyc.submittedAt)}', style: muted),
          if (kyc.verifiedAt != null)
            Text('Verified ${formatDateTime(kyc.verifiedAt)}${kyc.verifiedByName != null ? ' by ${kyc.verifiedByName}' : ''}', style: muted),
          if (kyc.updatedAt != null) Text('Updated ${formatDateTime(kyc.updatedAt)}', style: muted),
        ],
      ),
    );
  }
}

class _RuleCard extends ConsumerWidget {
  const _RuleCard({required this.kyc, required this.canUpdate});

  final Kyc kyc;
  final bool canUpdate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = kyc.orderRule;
    final muted = TextStyle(color: context.colors.textMuted, fontSize: 12.5);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border.all(color: context.colors.border), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Order rule', style: TextStyle(fontWeight: FontWeight.w700))),
              if (canUpdate)
                TextButton(
                  onPressed: () async {
                    final choice = await showKycOrderRuleSheet(context, title: 'Order rule for ${kyc.user.name}', current: r);
                    if (choice == null) return;
                    try {
                      await ref
                          .read(kycRepositoryProvider)
                          .setOrderRule(kyc.userId, mode: choice.mode, limit: choice.limit, period: choice.period);
                      ref.invalidate(adminKycProvider(kyc.userId));
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not update.')));
                      }
                    }
                  },
                  child: const Text('Change'),
                ),
            ],
          ),
          if (r == null)
            Text('—', style: muted)
          else ...[
            Text(
              '${r.isOverride ? kycOrderModeLabel(r.mode) : 'Follows global rule (${kycOrderModeLabel(r.mode).toLowerCase()})'}'
              '${r.mode == 'LIMIT_UNVERIFIED' ? ' · ${r.limit} ${kycPeriodLabel(r.period)}' : ''}',
            ),
            const SizedBox(height: 4),
            Text(
              [
                r.canCreateOrder ? 'Can create orders' : 'Blocked from creating orders',
                if (r.mode == 'LIMIT_UNVERIFIED' && !r.verified) 'Used ${r.used}, ${r.remaining == null ? 'unlimited' : '${r.remaining} left'}',
              ].join(' · '),
              style: muted,
            ),
            if (r.message?.isNotEmpty ?? false) ...[const SizedBox(height: 4), Text('Customer sees: ${r.message}', style: muted)],
          ],
        ],
      ),
    );
  }
}

class _NotesCard extends ConsumerWidget {
  const _NotesCard({required this.kyc, required this.canUpdate});

  final Kyc kyc;
  final bool canUpdate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = kyc.adminNotes;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border.all(color: context.colors.border), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Admin notes', style: TextStyle(fontWeight: FontWeight.w700))),
              if (canUpdate)
                TextButton(
                  onPressed: () async {
                    final text = await _askText(context, 'Admin notes', 'Only admins see these', notes, 'Save');
                    if (text == null) return;
                    try {
                      await ref.read(kycRepositoryProvider).updateForUser(kyc.userId, {'adminNotes': text.isEmpty ? null : text});
                      ref.invalidate(adminKycProvider(kyc.userId));
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not save.')));
                      }
                    }
                  },
                  child: const Text('Edit'),
                ),
            ],
          ),
          Text(notes?.isNotEmpty == true ? notes! : 'No notes.', style: TextStyle(color: context.colors.textMuted, fontSize: 13)),
        ],
      ),
    );
  }
}
