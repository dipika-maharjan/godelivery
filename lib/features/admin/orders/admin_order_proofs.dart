import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/payment_display.dart';
import '../../../data/admin_lists_repository.dart';
import '../../../models/order.dart';
import '../widgets/admin_data_table.dart';

final _proofUrlProvider = FutureProvider.autoDispose.family<String, (String, String)>((ref, ids) {
  return ref.watch(adminListsRepositoryProvider).proofDownloadUrl(ids.$1, ids.$2);
});

Uint8List? _decodeDataUrl(String? dataUrl) {
  if (dataUrl == null || dataUrl.isEmpty) return null;
  final comma = dataUrl.indexOf(',');
  try {
    return base64Decode(comma >= 0 ? dataUrl.substring(comma + 1) : dataUrl);
  } catch (_) {
    return null;
  }
}

/// Payment proofs on an order: kind, submitter, photo, signature, note,
/// status; approve / reject pending ones.
class AdminPaymentProofsSection extends ConsumerStatefulWidget {
  const AdminPaymentProofsSection({super.key, required this.order, required this.onChanged});

  final Order order;
  final VoidCallback onChanged;

  @override
  ConsumerState<AdminPaymentProofsSection> createState() => _AdminPaymentProofsSectionState();
}

class _AdminPaymentProofsSectionState extends ConsumerState<AdminPaymentProofsSection> {
  String? _busy;

  Future<void> _approve(OrderPaymentProof p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Approve proof?'),
        content: Text(p.kind == PaymentProofKind.codAmount ? 'Marks the COD amount as collected.' : 'Marks the delivery charge as paid.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Approve')),
        ],
      ),
    );
    if (ok != true) return;
    await _do(p, () => ref.read(adminListsRepositoryProvider).approveProof(widget.order.id, p.id), 'Proof approved.');
  }

  Future<void> _reject(OrderPaymentProof p) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Reject proof'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Reason (shown to the submitter)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(d, controller.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (reason == null || reason.isEmpty) return;
    await _do(p, () => ref.read(adminListsRepositoryProvider).rejectProof(widget.order.id, p.id, reason), 'Proof rejected.');
  }

  Future<void> _do(OrderPaymentProof p, Future<void> Function() body, String done) async {
    setState(() => _busy = p.id);
    try {
      await body();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      widget.onChanged();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _zoom(Widget image) {
    showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: InteractiveViewer(child: image),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final proofs = [...widget.order.paymentProofs]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (proofs.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text('Payment proofs (${proofs.length})', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final p in proofs) _card(context, p),
      ],
    );
  }

  Widget _card(BuildContext context, OrderPaymentProof p) {
    final status = switch (p.status) {
      PaymentProofStatus.pending => 'PENDING',
      PaymentProofStatus.approved => 'APPROVED',
      PaymentProofStatus.rejected => 'REJECTED',
    };
    final signature = _decodeDataUrl(p.signatureDataUrl);
    final busy = _busy == p.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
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
                  '${paymentProofKindLabel(p.kind)} · ${p.currency} ${p.amount}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              StatusPill(humanize(status), color: statusColor(status)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              'by ${p.submittedByName ?? 'unknown'} (${humanize(p.submitterRole)})',
              '${humanize(orderLegToJson(p.leg))} leg',
              paymentMethodDisplayFor(p.paymentMethod).label,
              fmtDate(p.createdAt.toLocal(), time: true),
            ].join(' · '),
            style: TextStyle(fontSize: 12, color: context.colors.textMuted),
          ),
          if (p.note?.isNotEmpty ?? false) ...[const SizedBox(height: 6), Text('"${p.note}"')],
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (p.mediaAssetId != null)
                Consumer(
                  builder: (context, ref, _) {
                    final url = ref.watch(_proofUrlProvider((widget.order.id, p.id)));
                    return url.when(
                      loading: () => const SizedBox(width: 120, height: 120, child: Center(child: CircularProgressIndicator())),
                      error: (e, _) => SizedBox(
                        width: 120,
                        height: 120,
                        child: Center(
                          child: Text('Photo unavailable', style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
                        ),
                      ),
                      data: (u) => GestureDetector(
                        onTap: () => _zoom(Image.network(u)),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(u, width: 120, height: 120, fit: BoxFit.cover),
                        ),
                      ),
                    );
                  },
                ),
              if (signature != null)
                GestureDetector(
                  onTap: () => _zoom(Container(color: Colors.white, child: Image.memory(signature))),
                  child: Container(
                    width: 180,
                    height: 120,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.colors.border),
                    ),
                    child: Column(
                      children: [
                        Expanded(child: Image.memory(signature, fit: BoxFit.contain)),
                        const Text('Signature', style: TextStyle(fontSize: 10, color: Colors.black54)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (p.status != PaymentProofStatus.pending && (p.reviewedByName != null || p.rejectionReason != null)) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (p.reviewedByName != null) 'Reviewed by ${p.reviewedByName}',
                if (p.reviewedAt != null) fmtDate(p.reviewedAt!.toLocal(), time: true),
                if (p.rejectionReason != null) 'Reason: ${p.rejectionReason}',
              ].join(' · '),
              style: TextStyle(fontSize: 12, color: context.colors.textMuted),
            ),
          ],
          if (p.status == PaymentProofStatus.pending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : () => _approve(p),
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: const Text('Approve'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => _reject(p),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  icon: const Icon(LucideIcons.x, size: 16),
                  label: const Text('Reject'),
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Customers' star ratings for this order's riders.
class AdminOrderRatings extends StatelessWidget {
  const AdminOrderRatings({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final ratings = order.riderRatings;
    if (ratings.isEmpty) return const SizedBox.shrink();
    String riderName(OrderRiderRating r) {
      if (order.pickupRider?.id == r.riderId) return order.pickupRider!.name;
      if (order.deliveryRider?.id == r.riderId) return order.deliveryRider!.name;
      return 'Rider';
    }

    String raterName(OrderRiderRating r) {
      if (r.raterId == order.senderId) return order.senderName ?? 'Sender';
      if (r.raterId == order.receiverId) return order.receiverName;
      return 'Customer';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text('Rider ratings', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final r in ratings)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Text('${'★' * r.stars}${'☆' * (5 - r.stars).clamp(0, 5)}', style: const TextStyle(color: Colors.amber, fontSize: 16)),
            title: Text('${riderName(r)} · ${humanize(orderLegToJson(r.leg))}'),
            subtitle: Text(
              ['by ${raterName(r)}', if (r.comment?.isNotEmpty ?? false) '"${r.comment}"', fmtDate(r.createdAt.toLocal())].join(' · '),
            ),
          ),
      ],
    );
  }
}
