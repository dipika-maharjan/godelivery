import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_format.dart';
import '../../data/kyc_repository.dart';
import '../../models/kyc.dart';
import 'kyc_widgets.dart';

/// Opens the signed-in user's KYC page (customer or rider).
void openKycPage(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KycPage()));
}

/// KYC for the signed-in user, then submit for review. Customers: photo,
/// legal/business name, PAN/VAT number and certificate photo. Riders:
/// citizenship, vehicle, licence, blue book and document photos.
class KycPage extends ConsumerWidget {
  const KycPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kyc = ref.watch(myKycProvider);
    return Scaffold(
      appBar: AppBar(title: Text(kyc.valueOrNull?.isRider == true ? 'Rider verification' : 'Business verification')),
      body: kyc.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(e is ApiException ? e.message : 'Could not load your verification details.', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => ref.invalidate(myKycProvider), child: const Text('Retry')),
              ],
            ),
          ),
        ),
        data: (k) => RefreshIndicator(
          onRefresh: () => ref.refresh(myKycProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              _StatusCard(kyc: k),
              const SizedBox(height: 12),
              OrderRuleBanner(rule: k.orderRule),
              const SizedBox(height: 20),
              KycEditForm(
                key: ValueKey('${k.status}-${k.updatedAt}'),
                kyc: k,
                onSave: (body, submit) async {
                  await ref.read(kycRepositoryProvider).updateMine(body);
                  ref.invalidate(myKycProvider);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(submit ? 'Submitted for verification.' : 'Saved.')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.kyc});

  final Kyc kyc;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.colors.textMuted, fontSize: 12.5);
    final hint = switch (kyc.status) {
      'NOT_SUBMITTED' when kyc.isRider => 'Add your ID, licence and vehicle details and submit them so we can verify you.',
      'VERIFIED' when kyc.isRider => 'You are verified. Changing details sends it back for review.',
      'NOT_SUBMITTED' => 'Add your business details and submit them so we can verify your account.',
      'PENDING' => "We're reviewing your details. You can still update them.",
      'VERIFIED' => 'Your business is verified. Changing details sends it back for review.',
      'REJECTED' => 'Please fix the issue below and submit again.',
      _ => null,
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.badgeCheck, size: 18),
              const SizedBox(width: 8),
              const Expanded(child: Text('Status', style: TextStyle(fontWeight: FontWeight.w700))),
              KycStatusChip(status: kyc.status),
            ],
          ),
          if (hint != null) ...[const SizedBox(height: 8), Text(hint, style: muted)],
          if (kyc.status == 'REJECTED' && (kyc.rejectionReason?.isNotEmpty ?? false)) ...[
            const SizedBox(height: 8),
            Text('Reason: ${kyc.rejectionReason}', style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ],
          if (kyc.submittedAt != null) ...[
            const SizedBox(height: 8),
            Text('Submitted ${formatDateTime(kyc.submittedAt)}', style: muted),
          ],
          if (kyc.verifiedAt != null && kyc.status == 'VERIFIED')
            Text('Verified ${formatDateTime(kyc.verifiedAt)}', style: muted),
        ],
      ),
    );
  }
}
