import 'package:flutter/material.dart';
import '../../../core/widgets/floating_nav.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/order_repository.dart';
import '../../../models/order.dart';
import '../../../providers/rider_availability_provider.dart';
import '../../../providers/rider_jobs_provider.dart';
import '../../../widgets/rider_availability_card.dart';
import '../../../widgets/active_consignment_card.dart';
import '../widgets/cash_to_collect.dart';

class AvailableJobsPage extends ConsumerWidget {
  const AvailableJobsPage({super.key});

  Future<void> _claim(
    BuildContext context,
    WidgetRef ref,
    Order order,
    RiderJobLeg leg,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Claim this ${leg == RiderJobLeg.pickup ? 'pickup' : 'delivery'}?',
        ),
        content: const Text(
          'This reserves the order for you, pending admin approval.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Claim'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final repo = ref.read(orderRepositoryProvider);
      if (leg == RiderJobLeg.pickup) {
        await repo.claimPickup(order.id);
      } else {
        await repo.claimDelivery(order.id);
      }
      await ref.read(availableJobsProvider.notifier).refresh();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Claimed — waiting for admin approval.')),
      );
    } catch (e) {
      // 403 = the API thinks this rider is offline (e.g. taken offline on
      // another device) — resync so the claim buttons reflect it.
      if (e is ApiException && e.statusCode == 403) {
        ref.read(riderAvailabilityProvider.notifier).load();
      }
      final message = e is ApiException
          ? e.message
          : 'Could not claim this order.';
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leg = ref.watch(availableJobsLegProvider);
    final jobs = ref.watch(availableJobsProvider);
    final assigned = ref.watch(riderAssignedOrdersProvider);
    final availability = ref.watch(riderAvailabilityProvider);
    // Only once loaded — a rider whose status is still loading shouldn't
    // see the "you're offline" banner flash.
    final offline = availability.rider != null && !availability.isOnline;
    final activeOrder = assigned.valueOrNull
        ?.where((order) => activeConsignmentStatuses.contains(order.status))
        .firstOrNull;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              'Available jobs',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
          ),
          const RiderAvailabilityCard(),
          if (offline)
            _GoOnlineBanner(
              busy: availability.acting,
              onGoOnline: () => goOnlineWithLocation(context, ref),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: context.colors.cardAlt,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _LegSegment(
                      label: 'Pickup',
                      selected: leg == RiderJobLeg.pickup,
                      onTap: () =>
                          ref.read(availableJobsLegProvider.notifier).state =
                              RiderJobLeg.pickup,
                    ),
                  ),
                  Expanded(
                    child: _LegSegment(
                      label: 'Delivery',
                      selected: leg == RiderJobLeg.delivery,
                      onTap: () =>
                          ref.read(availableJobsLegProvider.notifier).state =
                              RiderJobLeg.delivery,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(availableJobsProvider.notifier).refresh(),
              child: jobs.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(
                  child: Text(
                    error is ApiException
                        ? error.message
                        : 'Something went wrong.',
                  ),
                ),
                data: (list) {
                  if (list.isEmpty && activeOrder == null) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      children: [
                        const SizedBox(height: 100),
                        Icon(
                          LucideIcons.packageSearch,
                          size: 44,
                          color: context.colors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No available jobs right now.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.colors.textMuted),
                        ),
                      ],
                    );
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(20, 4, 20, floatingNavClearance(context)),
                    itemCount: list.length + (activeOrder == null ? 0 : 1),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (activeOrder != null && index == 0) {
                        return ActiveConsignmentCard(
                          order: activeOrder,
                          subtitle: 'Your assigned delivery',
                        );
                      }
                      final order =
                          list[activeOrder == null ? index : index - 1];
                      return _JobTile(
                        order: order,
                        leg: leg,
                        // The API refuses claims from offline riders
                        // ("Go online to take jobs").
                        onClaim: availability.isOnline
                            ? () => _claim(context, ref, order, leg)
                            : null,
                      );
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

class _JobTile extends StatelessWidget {
  const _JobTile({
    required this.order,
    required this.leg,
    required this.onClaim,
  });

  final Order order;
  final RiderJobLeg leg;

  /// Null while the rider is offline — the button is disabled.
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final location = leg == RiderJobLeg.pickup
        ? order.pickupLocation
        : order.deliveryLocation;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                leg == RiderJobLeg.pickup
                    ? LucideIcons.store
                    : LucideIcons.mapPin,
                size: 16,
                color: context.colors.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  location.addressLine,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${order.trackingNumber} · ${order.totalWeightKg} kg · ${order.distanceKm.toStringAsFixed(1)} km',
            style: TextStyle(fontSize: 12, color: context.colors.textMuted),
          ),
          const SizedBox(height: 8),
          CashToCollectStrip(
            order: order,
            leg: leg == RiderJobLeg.pickup ? OrderLeg.pickup : OrderLeg.delivery,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onClaim,
              child: Text(onClaim == null ? 'Go online to claim' : 'Claim'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown above the job list while the rider is offline: claims are refused
/// until they go online (which needs phone location on).
class _GoOnlineBanner extends StatelessWidget {
  const _GoOnlineBanner({required this.busy, required this.onGoOnline});

  final bool busy;
  final VoidCallback onGoOnline;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.mapPinOff, size: 18, color: context.colors.text),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Go online to take jobs. Your phone location must be on.',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: busy ? null : onGoOnline,
            child: const Text('Go online'),
          ),
        ],
      ),
    );
  }
}

class _LegSegment extends StatelessWidget {
  const _LegSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.onPrimary : context.colors.text;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}
