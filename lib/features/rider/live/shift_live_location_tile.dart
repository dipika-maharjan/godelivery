import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import 'shift_live_location.dart';

/// "Live location for my shift" switch.
class ShiftLiveLocationTile extends ConsumerWidget {
  const ShiftLiveLocationTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shiftLiveLocationProvider);
    final last = state.lastPingAt;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: context.colors.cardAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: state.on,
        onChanged: state.busy
            ? null
            : (value) async {
                final error = await ref
                    .read(shiftLiveLocationProvider.notifier)
                    .setOn(value);
                if (error != null && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(error)));
                }
              },
        title: const Text(
          'Live location for my shift',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          state.on
              ? 'Dispatch can see where you are. Keep the app open.'
                    '${last != null ? ' Last sent ${DateFormat('h:mm:ss a').format(last)}.' : ''}'
              : 'Turn on while working so dispatch can assign nearby jobs.',
          style: const TextStyle(fontSize: 11.5),
        ),
      ),
    );
  }
}
