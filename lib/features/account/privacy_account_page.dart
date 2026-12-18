import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/share_helper.dart';
import '../../data/account_repository.dart';
import '../../providers/auth_provider.dart';
import 'password_page.dart';
import '../../core/utils/date_format.dart';

const privacyPolicyUrl = 'https://godelivery.godokan.com/help/privacy-policy';
const termsUrl = 'https://godelivery.godokan.com/help/terms-and-conditions';
const supportUrl = 'https://godelivery.godokan.com/help/support';
const deleteAccountHelpUrl =
    'https://godelivery.godokan.com/help/delete-account';

final myReportsProvider = FutureProvider.autoDispose<List<UserReport>>((ref) {
  return ref.watch(accountRepositoryProvider).myReports();
});

Future<void> openExternalUrl(BuildContext context, String url) async {
  final launched = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("Couldn't open the link.")));
  }
}

/// Download my data, deactivate, delete, my reports, policies — App Store
/// guideline 5.1.1(v). Reached from the customer Account tab and the rider
/// Profile tab.
class PrivacyAccountPage extends ConsumerStatefulWidget {
  const PrivacyAccountPage({super.key});

  @override
  ConsumerState<PrivacyAccountPage> createState() => _PrivacyAccountPageState();
}

class _PrivacyAccountPageState extends ConsumerState<PrivacyAccountPage> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final json = await ref.read(accountRepositoryProvider).exportData();
      final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
      await shareTextFile(
        json,
        fileName: 'godelivery-data-$date.json',
        subject: 'My GoDelivery data',
      );
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack("Couldn't export your data. Please try again.");
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _close({required bool delete}) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CloseAccountSheet(delete: delete),
    );
    if (done != true || !mounted) return;
    final message = delete
        ? 'Your account has been deleted.'
        : 'Your account is deactivated. Sign in again any time to reactivate it.';
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    await ref.read(authControllerProvider.notifier).logout();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(myReportsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & account')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            const _SectionTitle('Sign-in & security'),
            _Tile(
              icon: LucideIcons.keyRound,
              label: PasswordPage.labelFor(ref.watch(sessionInfoProvider)),
              subtitle: 'Sign in with your phone number or email',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PasswordPage()),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Your data'),
            _Tile(
              icon: LucideIcons.download,
              label: _exporting ? 'Preparing…' : 'Download my data',
              subtitle: 'Profile, orders, contacts and notifications as JSON',
              onTap: _exporting ? null : _export,
            ),
            const SizedBox(height: 10),
            _Tile(
              icon: LucideIcons.shieldCheck,
              label: 'Privacy policy',
              onTap: () => openExternalUrl(context, privacyPolicyUrl),
            ),
            const SizedBox(height: 10),
            _Tile(
              icon: LucideIcons.fileText,
              label: 'Terms and conditions',
              onTap: () => openExternalUrl(context, termsUrl),
            ),
            const SizedBox(height: 10),
            _Tile(
              icon: LucideIcons.lifeBuoy,
              label: 'Help & support',
              subtitle: 'support@godokan.com · +977-9852002009',
              onTap: () => openExternalUrl(context, supportUrl),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('My reports'),
            reports.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(
                e is ApiException ? e.message : "Couldn't load your reports.",
                style: TextStyle(color: context.colors.textMuted),
              ),
              data: (items) => items.isEmpty
                  ? Text(
                      'You haven\'t reported anything. To report a rider, '
                      'sender, receiver or shipment, open the order and tap '
                      'the flag icon.',
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 13,
                      ),
                    )
                  : Column(
                      children: [
                        for (final r in items) _ReportCard(report: r),
                      ],
                    ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Close account'),
            _Tile(
              icon: LucideIcons.circlePause,
              label: 'Deactivate account',
              subtitle:
                  'Pause your account. Sign in again to reactivate it.',
              onTap: () => _close(delete: false),
            ),
            const SizedBox(height: 10),
            _Tile(
              icon: LucideIcons.trash2,
              label: 'Delete account',
              subtitle: 'Permanently delete your account and personal data',
              destructive: true,
              onTap: () => _close(delete: true),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => openExternalUrl(context, deleteAccountHelpUrl),
              child: const Text('What happens when I delete my account?'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CloseAccountSheet extends ConsumerStatefulWidget {
  const _CloseAccountSheet({required this.delete});

  final bool delete;

  @override
  ConsumerState<_CloseAccountSheet> createState() => _CloseAccountSheetState();
}

class _CloseAccountSheetState extends ConsumerState<_CloseAccountSheet> {
  final _reason = TextEditingController();
  final _confirm = TextEditingController();
  AccountDeletionCheck? _check;
  String? _loadError;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    _confirm.addListener(() => setState(() {}));
    ref
        .read(accountRepositoryProvider)
        .deletionCheck()
        .then((c) {
          if (mounted) setState(() => _check = c);
        })
        .catchError((Object e) {
          if (mounted) {
            setState(
              () => _loadError = e is ApiException
                  ? e.message
                  : "Couldn't check your account.",
            );
          }
        });
  }

  @override
  void dispose() {
    _reason.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _pending = true);
    try {
      final repo = ref.read(accountRepositoryProvider);
      if (widget.delete) {
        await repo.delete(
          confirmation: _confirm.text.trim(),
          reason: _reason.text.trim(),
        );
      } else {
        await repo.deactivate(reason: _reason.text.trim());
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _pending = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final check = _check;
    final blocked = check == null || !check.canDelete;
    final canSubmit =
        !_pending &&
        !blocked &&
        (!widget.delete || _confirm.text.trim() == 'DELETE');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.delete ? 'Delete your account?' : 'Deactivate your account?',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              widget.delete
                  ? 'This permanently deletes your account. Your phone number, '
                        'email, saved contacts, notifications and sessions are '
                        'removed. You can sign up again later, but your history '
                        "won't come back."
                  : "You'll be signed out on every device, recurring shipments "
                        'pause and you get no notifications. Sign in again any '
                        'time to reactivate.',
              style: TextStyle(color: context.colors.textMuted, fontSize: 13.5),
            ),
            const SizedBox(height: 14),
            if (_loadError != null)
              Text(_loadError!, style: const TextStyle(color: AppColors.danger))
            else if (check == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              for (final b in check.blockers)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    b,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              if (widget.delete)
                for (final w in check.warnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• $w',
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              const SizedBox(height: 8),
              TextField(
                controller: _reason,
                enabled: !blocked && !_pending,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Why are you leaving? (optional)',
                ),
              ),
              if (widget.delete) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _confirm,
                  enabled: !blocked && !_pending,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Type DELETE to confirm',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: canSubmit ? _submit : null,
              child: Text(
                _pending
                    ? 'Working…'
                    : widget.delete
                    ? 'Delete permanently'
                    : 'Deactivate',
              ),
            ),
            TextButton(
              onPressed: _pending ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report});

  final UserReport report;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  reportReasons[report.reason] ?? report.reason,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                report.status.replaceAll('_', ' '),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: report.status == 'OPEN'
                      ? AppColors.danger
                      : context.colors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (report.trackingNumber != null) report.trackingNumber!,
              formatDateTime(report.createdAt),
            ].join(' · '),
            style: TextStyle(color: context.colors.textMuted, fontSize: 12),
          ),
          if (report.resolutionNote != null) ...[
            const SizedBox(height: 6),
            Text(report.resolutionNote!, style: const TextStyle(fontSize: 13)),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.danger : context.colors.text;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: context.colors.border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: context.colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
