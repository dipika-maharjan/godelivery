import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../data/auth_repository.dart';
import '../../models/auth.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/primary_button.dart';
import 'otp_verify_page.dart';
import 'sign_in_page.dart';

/// `GET /auth/config` — whether SMS codes can go out at all.
final authSmsEnabledProvider = FutureProvider.autoDispose<bool>((ref) {
  return ref.watch(authRepositoryProvider).smsEnabled();
});

/// New account: phone (always) + email (required while SMS is off, since
/// the code is emailed) → `/auth/signup/start` → code → the existing
/// details page (name, shop, password).
class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({super.key, this.prefill});

  /// The identify result that sent us here, to prefill the phone or email.
  final IdentifyResult? prefill;

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends ConsumerState<SignupPage> {
  late final _phoneController = TextEditingController(
    text: normalizeNepaliPhone(widget.prefill?.phoneNumber ?? '') ?? '',
  );
  late final _emailController = TextEditingController(
    text: widget.prefill?.email ?? '',
  );
  bool _submitting = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  bool get _smsEnabled =>
      widget.prefill?.smsEnabled ??
      ref.watch(authSmsEnabledProvider).value ??
      false;

  bool _isValid(bool smsEnabled) {
    if (!isValidNepaliMobileNumber(_phoneController.text)) return false;
    final email = _emailController.text.trim();
    if (email.isEmpty) return smsEnabled;
    return isValidEmail(email);
  }

  Future<void> _submit() async {
    final smsEnabled = _smsEnabled;
    if (!_isValid(smsEnabled) || _submitting) return;
    setState(() => _submitting = true);
    final phoneNumber = _phoneController.text.trim();
    final email = _emailController.text.trim().isEmpty
        ? null
        : _emailController.text.trim();
    try {
      final repo = ref.read(authRepositoryProvider);
      final sent = await repo.signupStart(
        phoneNumber: phoneNumber,
        email: email,
      );
      if (!mounted) return;
      context.push(
        '/sign-in/code',
        extra: CodeVerifyArgs(
          title: 'Verify your account',
          destination: sent.destination,
          resend: (ref) => ref
              .read(authRepositoryProvider)
              .signupStart(phoneNumber: phoneNumber, email: email),
          verify: (ref, code) => ref
              .read(authControllerProvider.notifier)
              .signupVerify(phoneNumber: phoneNumber, email: email, code: code),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'Could not send the code.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final smsEnabled = _smsEnabled;
    return Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Create account',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      smsEnabled
                          ? "We'll send a code to verify it's you."
                          : "We'll email you a code to verify it's you.",
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    NepaliPhoneField(
                      controller: _phoneController,
                      autofocus: _phoneController.text.isEmpty,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      controller: _emailController,
                      label: smsEnabled ? 'Email (optional)' : 'Email',
                      hint: 'you@example.com',
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      helperText: smsEnabled
                          ? null
                          : 'Your verification code is sent here.',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Send code',
              enabled: _isValid(smsEnabled),
              loading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
