import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/order_repository.dart';
import '../../models/order.dart';
import '../../providers/orders_provider.dart';

const _pickupDoneStatuses = {
  OrderStatus.pickedUp,
  OrderStatus.inTransit,
  OrderStatus.atWarehouse,
  OrderStatus.outForDelivery,
  OrderStatus.deliveredPendingVerification,
  OrderStatus.delivered,
  OrderStatus.returned,
};

const _deliveryDoneStatuses = {
  OrderStatus.deliveredPendingVerification,
  OrderStatus.delivered,
};

/// "Rate rider" for each finished leg (sender or receiver only); shows the
/// signed-in customer's existing rating with an edit option.
class RateRiderSection extends ConsumerWidget {
  const RateRiderSection({super.key, required this.order, required this.userId});

  final Order order;
  final String? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = userId;
    if (me == null || (order.senderId != me && order.receiverId != me)) {
      return const SizedBox.shrink();
    }
    final legs = <(OrderLeg, OrderRider)>[
      if (order.pickupRider != null && _pickupDoneStatuses.contains(order.status))
        (OrderLeg.pickup, order.pickupRider!),
      if (order.deliveryRider != null && _deliveryDoneStatuses.contains(order.status))
        (OrderLeg.delivery, order.deliveryRider!),
    ];
    if (legs.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Rate your rider', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final (leg, rider) in legs) ...[
          _RatingTile(
            order: order,
            leg: leg,
            rider: rider,
            mine: order.riderRatings
                .where((r) => r.leg == leg && r.raterId == me)
                .firstOrNull,
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _RatingTile extends ConsumerWidget {
  const _RatingTile({
    required this.order,
    required this.leg,
    required this.rider,
    this.mine,
  });

  final Order order;
  final OrderLeg leg;
  final OrderRider rider;
  final OrderRiderRating? mine;

  Future<void> _rate(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<(int, String)>(
      context: context,
      builder: (_) => _RateDialog(
        riderName: rider.name,
        initialStars: mine?.stars ?? 0,
        initialComment: mine?.comment ?? '',
      ),
    );
    if (result == null) return;
    try {
      await ref.read(orderRepositoryProvider).rateRider(
        order.id,
        leg: leg,
        stars: result.$1,
        comment: result.$2,
      );
      ref.invalidate(orderDetailProvider(order.id));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thanks for rating your rider.')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Could not save the rating.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.bike, size: 18, color: context.colors.text),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${leg == OrderLeg.pickup ? 'Pickup' : 'Delivery'} rider · ${rider.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                if (mine != null) ...[
                  const SizedBox(height: 2),
                  _Stars(stars: mine!.stars, size: 15),
                  if (mine!.comment != null && mine!.comment!.isNotEmpty)
                    Text(
                      mine!.comment!,
                      style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                    ),
                ],
              ],
            ),
          ),
          TextButton(
            onPressed: () => _rate(context, ref),
            child: Text(mine == null ? 'Rate rider' : 'Edit'),
          ),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.stars, this.size = 28, this.onTap});

  final int stars;
  final double size;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            onTap: onTap == null ? null : () => onTap!(i),
            child: Padding(
              padding: EdgeInsets.all(onTap == null ? 0 : 4),
              child: Icon(
                i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: i <= stars ? Colors.amber : context.colors.textMuted,
              ),
            ),
          ),
      ],
    );
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({
    required this.riderName,
    required this.initialStars,
    required this.initialComment,
  });

  final String riderName;
  final int initialStars;
  final String initialComment;

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late int _stars = widget.initialStars;
  late final _comment = TextEditingController(text: widget.initialComment);

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Rate ${widget.riderName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Stars(stars: _stars, size: 34, onTap: (v) => setState(() => _stars = v)),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Comment (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _stars == 0
              ? null
              : () => Navigator.of(context).pop((_stars, _comment.text)),
          child: const Text('Submit'),
        ),
      ],
    );
  }
}
