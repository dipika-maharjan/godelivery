import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/links/pending_campaign.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/campaigns_repository.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';

const _site = 'https://godelivery.com.np';

/// `/offers` — the app's version of godelivery.com.np/campaigns.
class OffersPage extends ConsumerWidget {
  const OffersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(publicOffersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Offers')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(publicOffersProvider.future),
        child: offers.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  e is ApiException ? e.message : "Couldn't load offers",
                ),
              ),
            ],
          ),
          data: (list) => list.isEmpty
              ? ListView(
                  children: const [
                    Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'No offers running right now — check back soon.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final o = list[i];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        leading: const Icon(Icons.card_giftcard_outlined),
                        title: Text(
                          o.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${o.reward} on ${o.orders}'),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/offers/${o.slug}'),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// `/offers/:slug` — one offer, opened from godelivery.com.np/campaigns/<slug>.
/// Signed out: remembers the code and goes to sign-in, where it's applied.
/// Signed in: applies it to the account right away.
class OfferDetailPage extends ConsumerStatefulWidget {
  const OfferDetailPage({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<OfferDetailPage> createState() => _OfferDetailPageState();
}

class _OfferDetailPageState extends ConsumerState<OfferDetailPage> {
  bool _busy = false;

  Future<void> _claim(PublicOffer o) async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      await ref.read(pendingCampaignProvider.notifier).set(o.code);
      if (mounted) context.go('/sign-in');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await ref.read(campaignsRepositoryProvider).join(o.code);
      showAppMessage(r.message);
    } on ApiException catch (e) {
      showAppMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = ref.watch(publicOfferProvider(widget.slug));
    final auth = ref.watch(authControllerProvider);
    final pending = ref.watch(pendingCampaignProvider);
    return Scaffold(
      appBar: AppBar(),
      body: offer.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  e is ApiException && e.statusCode == 404
                      ? 'This offer does not exist or has ended.'
                      : "Couldn't load this offer.",
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => context.go('/offers'),
                  child: const Text('See current offers'),
                ),
              ],
            ),
          ),
        ),
        data: (o) {
          final signedIn = auth.isAuthenticated;
          final isCustomer =
              auth.user == null || auth.user!.role == UserRole.customer;
          final blockedForExisting = signedIn && o.newUsersOnly;
          final note = switch (o.state) {
            'SCHEDULED' => "This offer hasn't started yet.",
            'ENDED' => 'This offer has ended.',
            'FULL' => 'All spots for this offer have been taken.',
            'INACTIVE' => 'This offer is paused.',
            _ => null,
          };
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Chip(text: o.reward, dark: true),
                  if (o.isOpen && o.spotsLeft != null)
                    _Chip(text: 'Only ${o.spotsLeft} spots left'),
                  if (note != null) _Chip(text: note),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                o.title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                (o.description?.isNotEmpty ?? false)
                    ? o.description!
                    : '${o.reward} on ${o.orders}.',
                style: TextStyle(color: context.colors.textMuted, fontSize: 15),
              ),
              const SizedBox(height: 20),
              if (o.requiresCode) _CodeBox(code: o.code),
              if (!o.requiresCode)
                Text(
                  'No code needed — the offer is added to your account automatically.',
                  style: TextStyle(color: context.colors.textMuted),
                ),
              const SizedBox(height: 20),
              if (pending == o.code && !signedIn)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Saved — it will be applied when you sign in or sign up.',
                    style: TextStyle(color: context.colors.textMuted),
                  ),
                ),
              FilledButton(
                onPressed:
                    !o.isOpen || _busy || blockedForExisting || !isCustomer
                    ? null
                    : () => _claim(o),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        signedIn
                            ? 'Add to my account'
                            : (o.newUsersOnly
                                  ? 'Sign up to get this offer'
                                  : 'Sign up or log in'),
                      ),
              ),
              if (blockedForExisting)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'This offer is for new accounts only.',
                    style: TextStyle(color: context.colors.textMuted),
                  ),
                ),
              const SizedBox(height: 24),
              _Fact(
                icon: Icons.local_shipping_outlined,
                text: '${o.reward} on ${o.orders}',
              ),
              if (o.zoneName != null)
                _Fact(
                  icon: Icons.place_outlined,
                  text: 'Pickup and delivery inside ${o.zoneName}',
                ),
              if (o.maxWeightKg != null)
                _Fact(
                  icon: Icons.scale_outlined,
                  text:
                      'Parcels up to ${o.maxWeightKg!.toStringAsFixed(o.maxWeightKg! % 1 == 0 ? 0 : 1)} kg',
                ),
              if (o.maxParticipants != null)
                _Fact(
                  icon: Icons.group_outlined,
                  text:
                      'First ${o.maxParticipants} ${o.newUsersOnly ? 'new shops' : 'shops'}',
                ),
              if (o.endsAt != null)
                _Fact(
                  icon: Icons.event_outlined,
                  text:
                      'Ends ${MaterialLocalizations.of(context).formatMediumDate(o.endsAt!.toLocal())}',
                ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('$_site/campaigns/${o.slug}#terms'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Full terms'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, this.dark = false});

  final String text;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: dark ? Colors.black : null,
        border: dark ? null : Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: dark ? Colors.white : null,
        ),
      ),
    );
  }
}

class _CodeBox extends StatelessWidget {
  const _CodeBox({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        Clipboard.setData(ClipboardData(text: code));
        showAppMessage('Code $code copied');
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Theme.of(context).dividerColor, width: 2),
        ),
        child: Row(
          children: [
            Text('Code', style: TextStyle(color: context.colors.textMuted)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                code,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
              ),
            ),
            const Icon(Icons.copy, size: 18),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// Shown on sign-in/sign-up screens while a code from a link is waiting.
class PendingOfferBanner extends ConsumerWidget {
  const PendingOfferBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(pendingCampaignProvider);
    if (code == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.card_giftcard_outlined, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Offer $code will be applied when you continue.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          IconButton(
            tooltip: 'Remove offer',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => ref.read(pendingCampaignProvider.notifier).clear(),
          ),
        ],
      ),
    );
  }
}
