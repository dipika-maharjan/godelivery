import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../providers/rider_availability_provider.dart';

/// The rider "go online" flow: phone location must be on and permitted
/// before the rider can go online, and the current position is sent with
/// the request. Explains (and offers to open Settings for) whatever is
/// missing. Returns true once the rider is online.
Future<bool> goOnlineWithLocation(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(riderAvailabilityProvider.notifier);
  final problem = await controller.ensureLocationReady();
  if (!context.mounted) return false;
  switch (problem) {
    case RiderLocationProblem.servicesOff:
      final open = await _askToOpenSettings(
        context,
        title: 'Turn on location',
        message:
            'Your phone location is off. Turn it on to go online and take '
            'jobs — customers and admins see where you are while you ride.',
      );
      if (open) await Geolocator.openLocationSettings();
      return false;
    case RiderLocationProblem.permissionBlocked:
      final open = await _askToOpenSettings(
        context,
        title: 'Allow location access',
        message:
            'Location access is blocked for GoDelivery. Allow it in '
            'Settings to go online.',
      );
      if (open) await Geolocator.openAppSettings();
      return false;
    case RiderLocationProblem.permissionDenied:
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Location permission is needed to go online. You can only take '
            'jobs while sharing your location.',
          ),
        ),
      );
      return false;
    case null:
      break;
  }
  final error = await controller.goOnline();
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
  return error == null;
}

Future<bool> _askToOpenSettings(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Open settings'),
        ),
      ],
    ),
  );
  return result == true;
}

class RiderAvailabilityCard extends ConsumerStatefulWidget {
  const RiderAvailabilityCard({super.key});

  @override
  ConsumerState<RiderAvailabilityCard> createState() =>
      _RiderAvailabilityCardState();
}

class _RiderAvailabilityCardState extends ConsumerState<RiderAvailabilityCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(riderAvailabilityProvider.notifier).load(),
    );
  }

  Future<void> _toggleAvailability(bool value) async {
    if (value) {
      await goOnlineWithLocation(context, ref);
      return;
    }
    final error = await ref.read(riderAvailabilityProvider.notifier).goOffline();
    if (error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final availability = ref.watch(riderAvailabilityProvider);
    final rider = availability.rider;
    if (rider == null) {
      return const SizedBox(
        height: 64,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final online = rider.isAvailable;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 2, 20, 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: online ? AppColors.primary : context.colors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: context.colors.shadowSoft,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: online
                  ? AppColors.primary.withValues(alpha: 0.18)
                  : context.colors.cardAlt,
              shape: BoxShape.circle,
            ),
            child: Icon(
              online ? LucideIcons.radio : LucideIcons.power,
              size: 19,
              color: online ? AppColors.onPrimary : context.colors.textMuted,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  online ? 'You are online' : 'You are offline',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  online
                      ? 'Ready to receive new deliveries'
                      : 'Turn on location and go online to take jobs',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: context.colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (availability.acting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Switch(
              value: online,
              onChanged: _toggleAvailability,
              activeTrackColor: AppColors.primary,
              activeThumbColor: AppColors.onPrimary,
            ),
        ],
      ),
    );
  }
}
