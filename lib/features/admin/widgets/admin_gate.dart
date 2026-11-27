import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_access_repository.dart';

/// Shows [child] only when the signed-in admin holds [permission]; the API
/// enforces the same rule, this just avoids a screen full of errors.
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key, required this.permission, required this.child, this.what});

  final String permission;
  final Widget child;
  final String? what;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(adminAccessProvider);
    return access.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => child,
      data: (a) => a.can(permission) ? child : NoAccessView(what: what),
    );
  }
}

class NoAccessView extends StatelessWidget {
  const NoAccessView({super.key, this.what});

  final String? what;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.shieldOff, size: 40, color: context.colors.textMuted),
            const SizedBox(height: 12),
            const Text('No access', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 6),
            Text(
              "Your admin role doesn't include ${what ?? 'this section'}. Ask a super admin to update it.",
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
