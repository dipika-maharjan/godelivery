import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/payment_display.dart';
import '../../data/media_repository.dart';
import '../../data/order_repository.dart';
import '../../models/order.dart';
import '../../providers/orders_provider.dart';
import '../../widgets/signature_pad.dart';
import '../../core/utils/date_format.dart';

/// Proof kinds a customer may submit on [order]: the delivery charge when
/// they're its payer (sender if payer SENDER, else receiver) and it isn't
/// paid yet; the COD amount when they're the receiver and it's still owed.
List<PaymentProofKind> customerProofKinds(Order order, String? userId) {
  if (userId == null) return const [];
  if (order.status == OrderStatus.cancelled) return const [];
  final isSender = order.senderId == userId;
  final isReceiver = order.receiverId == userId;
  final chargePayer = order.payer == OrderPayer.sender ? isSender : isReceiver;
  final hasCod = (double.tryParse(order.codAmount ?? '') ?? 0) > 0;
  return [
    if (chargePayer && order.paymentStatus != PaymentStatus.paid)
      PaymentProofKind.deliveryCharge,
    if (isReceiver && hasCod && order.codCollectedAt == null)
      PaymentProofKind.codAmount,
  ];
}

/// Proof kinds a rider on [leg] may submit: the delivery charge when the
/// payer is at their stop; the COD amount on the delivery leg.
List<PaymentProofKind> riderProofKinds(Order order, OrderLeg? leg) {
  if (leg == null) return const [];
  final payerHere = leg == OrderLeg.pickup
      ? order.payer == OrderPayer.sender
      : order.payer == OrderPayer.receiver;
  final hasCod = (double.tryParse(order.codAmount ?? '') ?? 0) > 0;
  return [
    if (payerHere) PaymentProofKind.deliveryCharge,
    if (leg == OrderLeg.delivery && hasCod) PaymentProofKind.codAmount,
  ];
}

/// Payment proofs on an order plus the "Upload payment proof" button when
/// [allowedKinds] isn't empty.
class PaymentProofsSection extends ConsumerWidget {
  const PaymentProofsSection({
    super.key,
    required this.order,
    required this.allowedKinds,
    this.asRider = false,
  });

  final Order order;
  final List<PaymentProofKind> allowedKinds;
  final bool asRider;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PaymentProofSheet(
        order: order,
        kinds: allowedKinds,
        asRider: asRider,
      ),
    );
    if (submitted == true) {
      ref.invalidate(orderDetailProvider(order.id));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment proof submitted for review.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proofs = order.paymentProofs.reversed.toList();
    if (proofs.isEmpty && allowedKinds.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Payment proofs', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final p in proofs) ...[
          PaymentProofTile(orderId: order.id, proof: p),
          const SizedBox(height: 8),
        ],
        if (proofs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              asRider
                  ? 'Take a photo of the payment or have the payer sign as evidence.'
                  : 'Paid by transfer or wallet? Upload a screenshot so we can confirm it.',
              style: TextStyle(fontSize: 12.5, color: context.colors.textMuted),
            ),
          ),
        if (allowedKinds.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _open(context, ref),
            icon: const Icon(LucideIcons.receipt, size: 16),
            label: const Text('Upload payment proof'),
          ),
      ],
    );
  }
}

class PaymentProofTile extends ConsumerWidget {
  const PaymentProofTile({super.key, required this.orderId, required this.proof});

  final String orderId;
  final OrderPaymentProof proof;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (label, color) = switch (proof.status) {
      PaymentProofStatus.approved => ('Approved', AppColors.success),
      PaymentProofStatus.rejected => ('Rejected', AppColors.danger),
      PaymentProofStatus.pending => ('Under review', Colors.orange),
    };
    final signature = _decodeDataUrl(proof.signatureDataUrl);
    return Container(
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
                  '${paymentProofKindLabel(proof.kind)} · ${proof.currency} ${proof.amount}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  label,
                  style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            [
              paymentMethodDisplayFor(proof.paymentMethod).label,
              '${proof.submitterRole == 'RIDER' ? 'Rider' : 'Customer'}'
                  '${proof.submittedByName != null ? ' ${proof.submittedByName}' : ''}',
              formatDateTime(proof.createdAt),
            ].join(' · '),
            style: TextStyle(fontSize: 11.5, color: context.colors.textMuted),
          ),
          if (proof.note != null && proof.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(proof.note!, style: const TextStyle(fontSize: 12.5)),
          ],
          if (proof.status == PaymentProofStatus.rejected &&
              proof.rejectionReason != null) ...[
            const SizedBox(height: 4),
            Text(
              'Reason: ${proof.rejectionReason}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
            ),
          ],
          if (proof.mediaAssetId != null || signature != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (proof.mediaAssetId != null)
                  _ProofPhoto(orderId: orderId, proofId: proof.id),
                if (proof.mediaAssetId != null && signature != null)
                  const SizedBox(width: 8),
                if (signature != null)
                  GestureDetector(
                    onTap: () => _showImage(context, Image.memory(signature)),
                    child: Container(
                      width: 110,
                      height: 72,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: context.colors.border),
                      ),
                      child: Image.memory(signature, fit: BoxFit.contain),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Uint8List? _decodeDataUrl(String? url) {
  if (url == null || !url.startsWith('data:')) return null;
  try {
    return UriData.parse(url).contentAsBytes();
  } catch (_) {
    return null;
  }
}

void _showImage(BuildContext context, Widget image) {
  showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: InteractiveViewer(child: image),
    ),
  );
}

final _proofPhotoUrlProvider =
    FutureProvider.family<String, ({String orderId, String proofId})>((ref, key) {
      return ref
          .watch(orderRepositoryProvider)
          .paymentProofPhotoUrl(key.orderId, key.proofId);
    });

class _ProofPhoto extends ConsumerWidget {
  const _ProofPhoto({required this.orderId, required this.proofId});

  final String orderId;
  final String proofId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(_proofPhotoUrlProvider((orderId: orderId, proofId: proofId)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 72,
        height: 72,
        child: url.when(
          loading: () => ColoredBox(color: context.colors.cardAlt),
          error: (_, _) => ColoredBox(
            color: context.colors.cardAlt,
            child: const Icon(LucideIcons.imageOff, size: 18),
          ),
          data: (u) => GestureDetector(
            onTap: () => _showImage(context, Image.network(u)),
            child: Image.network(u, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet: kind, photo/screenshot, signature, note → upload + submit.
/// Pops true once submitted.
class PaymentProofSheet extends ConsumerStatefulWidget {
  const PaymentProofSheet({
    super.key,
    required this.order,
    required this.kinds,
    this.asRider = false,
  });

  final Order order;
  final List<PaymentProofKind> kinds;
  final bool asRider;

  @override
  ConsumerState<PaymentProofSheet> createState() => _PaymentProofSheetState();
}

class _PaymentProofSheetState extends ConsumerState<PaymentProofSheet> {
  late PaymentProofKind _kind = widget.kinds.first;
  final _note = TextEditingController();
  Uint8List? _photo;
  String? _photoName;
  String? _signature;
  bool _submitting = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1800,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That image is over 10 MB.')),
        );
      }
      return;
    }
    setState(() {
      _photo = bytes;
      _photoName = picked.name;
    });
  }

  Future<void> _sign() async {
    final signature = await showSignatureDialog(
      context,
      title: 'Payer signature',
      message: widget.asRider
          ? 'Ask the person paying to sign to confirm the payment.'
          : 'Sign to confirm you made this payment.',
      confirmLabel: 'Use signature',
    );
    if (signature != null) setState(() => _signature = signature);
  }

  Future<void> _submit() async {
    if (_photo == null && _signature == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a photo or a signature.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      String? assetId;
      if (_photo != null) {
        assetId = await ref.read(mediaRepositoryProvider).uploadImage(
          purpose: 'PAYMENT_PROOF',
          filename: _photoName ?? 'payment-proof.jpg',
          bytes: _photo!,
        );
      }
      await ref.read(orderRepositoryProvider).submitPaymentProof(
        widget.order.id,
        assetId: assetId,
        signature: _signature,
        kind: _kind,
        note: _note.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : 'Could not submit the proof.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final amount = _kind == PaymentProofKind.codAmount ? order.codAmount : order.amount;
    final signatureBytes = _decodeDataUrl(_signature);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Payment proof', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${order.trackingNumber} · ${paymentMethodDisplayFor(order.paymentMethod).label}'
              ' · ${order.currency} ${amount ?? '-'}',
              style: TextStyle(color: context.colors.textMuted, fontSize: 12.5),
            ),
            if (widget.kinds.length > 1) ...[
              const SizedBox(height: 14),
              SegmentedButton<PaymentProofKind>(
                segments: [
                  for (final k in widget.kinds)
                    ButtonSegment(value: k, label: Text(paymentProofKindLabel(k))),
                ],
                selected: {_kind},
                onSelectionChanged: (v) => setState(() => _kind = v.first),
              ),
            ],
            const SizedBox(height: 16),
            Text('Photo or screenshot', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            if (_photo != null)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(_photo!, height: 160, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton.filledTonal(
                      onPressed: () => setState(() => _photo = null),
                      icon: const Icon(LucideIcons.x, size: 16),
                    ),
                  ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(LucideIcons.camera, size: 16),
                    label: const Text('Take photo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(LucideIcons.image, size: 16),
                    label: const Text('Screenshot / gallery'),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            Text('Signature', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            if (signatureBytes != null)
              Row(
                children: [
                  Container(
                    width: 160,
                    height: 80,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: context.colors.border),
                    ),
                    child: Image.memory(signatureBytes, fit: BoxFit.contain),
                  ),
                  const SizedBox(width: 8),
                  TextButton(onPressed: _sign, child: const Text('Sign again')),
                  TextButton(
                    onPressed: () => setState(() => _signature = null),
                    child: const Text('Remove'),
                  ),
                ],
              )
            else
              OutlinedButton.icon(
                onPressed: _sign,
                icon: const Icon(LucideIcons.signature, size: 16),
                label: Text(widget.asRider ? 'Get payer signature' : 'Add signature'),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. eSewa transaction ID',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Submitting…' : 'Submit proof'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
