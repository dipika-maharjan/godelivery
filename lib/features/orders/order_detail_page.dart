import 'package:flutter/material.dart';
import '../contacts/recurring_schedule_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/payment_display.dart';
import '../../core/utils/share_helper.dart';
import '../../core/utils/status_display.dart';
import '../../data/order_repository.dart';
import '../../models/location.dart';
import '../../models/order.dart';
import '../../providers/auth_provider.dart';
import '../../providers/orders_provider.dart';
import '../../widgets/live_rider_map_card.dart';
import '../../widgets/order_status_chip.dart';
import '../../widgets/location_picker.dart';
import '../../widgets/package_flags_row.dart';
import '../../widgets/package_images_row.dart';
import '../../widgets/pdf_viewer_page.dart';
import '../account/report_problem_sheet.dart';
import '../../models/payment_qr.dart';
import '../payments/payment_qr_sheet.dart';
import 'payment_proofs.dart';
import 'rate_rider_card.dart';
import '../../core/utils/date_format.dart';
import '../../models/place.dart';

const _trackingWebBaseUrl = 'https://godelivery.godokan.com/track';

class OrderDetailPage extends ConsumerWidget {
  const OrderDetailPage({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderDetailProvider(orderId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shipment'),
        actions: [
          ...order.maybeWhen(
            data: (value) => [
              IconButton(
                tooltip: 'Share',
                onPressed: () => shareText(
                  'Track my GoDelivery shipment ${value.trackingNumber}: '
                  '$_trackingWebBaseUrl/${value.trackingNumber}',
                  subject: 'GoDelivery tracking',
                ),
                icon: const Icon(LucideIcons.share2),
              ),
              ReportProblemButton(
                orderId: value.id,
                targets: [
                  const ReportTarget('ORDER', 'This shipment'),
                  if (value.deliveryRider != null || value.pickupRider != null)
                    const ReportTarget('RIDER', 'The rider'),
                  ReportTarget(
                    'USER',
                    value.senderId == ref.read(authControllerProvider).user?.id
                        ? 'The receiver'
                        : 'The sender',
                  ),
                ],
              ),
            ],
            orElse: () => const [],
          ),
        ],
      ),
      body: order.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text(
            error is ApiException ? error.message : 'Something went wrong.',
          ),
        ),
        data: (value) => _OrderDetailBody(order: value),
      ),
    );
  }
}

class _OrderDetailBody extends ConsumerStatefulWidget {
  const _OrderDetailBody({required this.order});

  final Order order;

  @override
  ConsumerState<_OrderDetailBody> createState() => _OrderDetailBodyState();
}

class _OrderDetailBodyState extends ConsumerState<_OrderDetailBody> {
  bool _cancelling = false;
  bool _updatingPickup = false;

  static const _terminalStatuses = {
    OrderStatus.delivered,
    OrderStatus.failedDelivery,
    OrderStatus.cancelled,
    OrderStatus.returned,
  };

  bool _canCancel(String? currentUserId) =>
      widget.order.senderId == currentUserId &&
      widget.order.pickupRiderAssignedAt == null &&
      !_terminalStatuses.contains(widget.order.status);

  Future<void> _confirmCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel shipment?'),
        content: const Text('Are you sure you want to cancel this shipment?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yes', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _cancel();
    }
  }

  Future<void> _cancel() async {
    setState(() => _cancelling = true);
    try {
      await ref.read(orderRepositoryProvider).cancel(widget.order.id);
      ref.invalidate(orderDetailProvider(widget.order.id));
      ref.invalidate(ordersProvider(OrderRoleFilter.sent));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Shipment cancelled.')));
    } catch (e) {
      final message = e is ApiException
          ? e.message
          : 'Could not cancel the shipment.';
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _editPickupLocation() async {
    final current = widget.order.pickupLocation;
    final picked = await LocationPicker.pickLocation(
      context,
      initialLocation: PickedLocation(
        latitude: current.latitude,
        longitude: current.longitude,
        address: current.addressLine,
        placeNodeId: current.placeNodeId,
        landmark: current.landmark,
        landmarkId: current.landmarkId,
        name: current.label,
      ),
      leg: LocationLeg.pickup,
    );
    if (picked == null || !mounted) return;

    setState(() => _updatingPickup = true);
    try {
      await ref
          .read(orderRepositoryProvider)
          .updatePickupLocation(
            widget.order.id,
            LocationInput(
              addressLine: picked.address ?? picked.name ?? 'Pickup location',
              latitude: picked.latitude,
              longitude: picked.longitude,
              landmark: picked.landmark,
              landmarkId: picked.landmarkId,
              placeNodeId: picked.placeNodeId,
            ),
          );
      ref.invalidate(orderDetailProvider(widget.order.id));
      ref.invalidate(ordersProvider(OrderRoleFilter.sent));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pickup location updated.')));
    } catch (e) {
      final message = e is ApiException
          ? e.message
          : 'Could not update the pickup location.';
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _updatingPickup = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final events = order.trackingEvents.reversed.toList();
    final currentUserId = ref.watch(authControllerProvider).user?.id;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              order.trackingNumber,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            OrderStatusChip(status: order.status),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${order.amount} ${order.currency} · ${order.distanceKm.toStringAsFixed(1)} km',
          style: TextStyle(color: context.colors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 10),
        _PaymentSummary(order: order),
        const SizedBox(height: 10),
        _AddressCard(
          icon: LucideIcons.calendarClock,
          label: 'Delivery type',
          address: order.deliveryType == DeliveryType.scheduled &&
                  order.scheduledPickupDate != null
              ? '${deliveryTypeLabel(order.deliveryType)} · Pickup on '
                  '${DateFormat('MMM d, y').format(order.scheduledPickupDate!)}'
                  '${order.pickupStartTime != null && order.pickupEndTime != null ? ' · ${order.pickupStartTime}–${order.pickupEndTime}' : ''}'
              : '${deliveryTypeLabel(order.deliveryType)} · As soon as possible',
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PdfViewerPage(
                  title: 'Invoice',
                  fileName: '${order.trackingNumber}-invoice.pdf',
                  loadBytes: () =>
                      ref.read(orderRepositoryProvider).getInvoicePdf(order.id),
                ),
              ),
            ),
            icon: const Icon(LucideIcons.fileText, size: 16),
            label: const Text('View invoice'),
          ),
        ),
        const SizedBox(height: 10),
        _AddressCard(
          icon: LucideIcons.userRound,
          label: 'Sender',
          address:
              '${order.senderName ?? order.senderShopName ?? 'Sender'} · ${order.senderPhoneNumber}',
        ),
        const SizedBox(height: 10),
        _AddressCard(
          icon: LucideIcons.store,
          label: 'Pickup',
          address: order.pickupLocation.addressLine,
        ),
        if (order.pickupContactName != null ||
            order.pickupContactPhone != null) ...[
          const SizedBox(height: 10),
          _AddressCard(
            icon: LucideIcons.userRound,
            label: 'Pickup contact',
            address: [
              order.pickupContactName,
              order.pickupContactPhone,
            ].whereType<String>().join(' · '),
          ),
        ],
        if (order.senderId == currentUserId) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(LucideIcons.repeat, size: 18),
            label: const Text('Make recurring'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () async {
              final saved = await showRecurringScheduleSheet(
                context,
                fromOrderId: order.id,
                defaultName: 'To ${order.receiverName}',
              );
              if (saved != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Scheduled: ${saved.scheduleText}')),
                );
              }
            },
          ),
        ],
        if (_canCancel(currentUserId)) ...[
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _updatingPickup ? null : _editPickupLocation,
              icon: const Icon(LucideIcons.pencil, size: 16),
              label: Text(
                _updatingPickup ? 'Updating...' : 'Edit pickup location',
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        _AddressCard(
          icon: LucideIcons.mapPin,
          label: 'Delivery to ${order.receiverName}',
          address: order.deliveryLocation.addressLine,
        ),
        if (order.pickupRider != null) ...[
          const SizedBox(height: 10),
          _AddressCard(
            icon: LucideIcons.bike,
            label: 'Pickup rider',
            address:
                '${order.pickupRider!.name} · ${order.pickupRider!.phoneNumber}',
          ),
        ],
        if (order.warehouse != null && order.warehouseArrivedAt != null) ...[
          const SizedBox(height: 10),
          _AddressCard(
            icon: LucideIcons.warehouse,
            label: 'At warehouse',
            address: order.warehouse!.name,
          ),
        ],
        if (order.deliveryRider != null) ...[
          const SizedBox(height: 10),
          _AddressCard(
            icon: LucideIcons.bike,
            label: 'Delivery rider',
            address:
                '${order.deliveryRider!.name} · ${order.deliveryRider!.phoneNumber}',
          ),
        ],
        const SizedBox(height: 24),
        Text('Packages', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        ...order.packages.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.package,
                      size: 16,
                      color: context.colors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(p.name)),
                    Text(
                      '${p.weightKg} kg',
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 24),
                  child: PackageFlagsRow(package: p),
                ),
                if (p.images.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(left: 24),
                    child: PackageImagesRow(images: p.images),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        if (customerProofKinds(order, currentUserId).isNotEmpty) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => showPaymentQr(
                context,
                orderId: order.id,
                kinds: [
                  for (final k in customerProofKinds(order, currentUserId))
                    k == PaymentProofKind.codAmount
                        ? OrderPaymentQrKind.codAmount
                        : OrderPaymentQrKind.deliveryCharge,
                ],
              ),
              icon: const Icon(LucideIcons.qrCode, size: 18),
              label: const Text('Pay now'),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (customerProofKinds(order, currentUserId).isNotEmpty ||
            order.paymentProofs.isNotEmpty) ...[
          PaymentProofsSection(
            order: order,
            allowedKinds: customerProofKinds(order, currentUserId),
          ),
          const SizedBox(height: 24),
        ],
        RateRiderSection(order: order, userId: currentUserId),
        if (liveTrackableStatuses.contains(order.status)) ...[
          LiveRiderMapCard.forOrder(order.id),
          const SizedBox(height: 24),
        ],
        Text('Timeline', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        ...events.asMap().entries.map(
          (entry) => _TimelineTile(
            event: entry.value,
            isLast: entry.key == events.length - 1,
            isCurrent: entry.key == 0,
          ),
        ),
        if (_canCancel(currentUserId)) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _cancelling ? null : _confirmCancel,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(_cancelling ? 'Cancelling…' : 'Cancel shipment'),
          ),
        ],
      ],
    );
  }
}

class _PaymentSummary extends StatelessWidget {
  const _PaymentSummary({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final method = paymentMethodDisplayFor(order.paymentMethod);
    final status = paymentStatusDisplayFor(order.paymentStatus);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _PaymentPill(
          icon: method.icon,
          label: method.label,
          color: context.colors.text,
          background: context.colors.cardAlt,
        ),
        _PaymentPill(
          icon: LucideIcons.userRound,
          label: order.payer == OrderPayer.sender ? 'Sender pays' : 'Receiver pays',
          color: context.colors.text,
          background: context.colors.cardAlt,
        ),
        _PaymentPill(
          icon: LucideIcons.circle,
          label: status.label,
          color: status.color,
          background: status.color.withValues(alpha: 0.12),
        ),
        if (order.codAmount != null)
          _PaymentPill(
            icon: LucideIcons.banknote,
            label: 'Collect ${order.codAmount} ${order.currency}',
            color: context.colors.text,
            background: context.colors.cardAlt,
          ),
      ],
    );
  }
}

class _PaymentPill extends StatelessWidget {
  const _PaymentPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.icon,
    required this.label,
    required this.address,
  });

  final IconData icon;
  final String label;
  final String address;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: context.colors.text),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: context.colors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(address, style: const TextStyle(fontSize: 13.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({
    required this.event,
    required this.isLast,
    required this.isCurrent,
  });

  final OrderTrackingEvent event;
  final bool isLast;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final display = statusDisplayFor(event.status);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isCurrent
                      ? display.color.withValues(alpha: 0.16)
                      : context.colors.cardAlt,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  display.icon,
                  size: 15,
                  color: isCurrent ? display.color : context.colors.textMuted,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(width: 2, color: context.colors.border),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  if (event.description != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      event.description!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.colors.textMuted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    formatDateTime(event.createdAt),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
