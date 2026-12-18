import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../data/auth_repository.dart';
import '../../models/auth.dart';
import '../../providers/auth_provider.dart';
import 'otp_verify_page.dart';
import '../offers/offers_pages.dart' show PendingOfferBanner;
import '../../widgets/app_text_field.dart';
import '../../widgets/password_field.dart';
import '../../widgets/primary_button.dart';

const _kCountryCode = '+977';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

bool isValidEmail(String value) => _emailPattern.hasMatch(value.trim());

/// Local 10-digit part of a Nepali mobile number typed with or without
/// +977 / spaces / dashes; null when [value] isn't one.
String? normalizeNepaliPhone(String value) {
  var digits = value.replaceAll(RegExp(r'[\s\-()]'), '');
  if (digits.startsWith('+')) digits = digits.substring(1);
  if (digits.length == 13 && digits.startsWith('977')) {
    digits = digits.substring(3);
  }
  return isValidNepaliMobileNumber(digits) ? digits : null;
}

/// A phone number (normalised to its 10 digits) or a trimmed email;
/// null when [value] is neither.
String? normalizeIdentifier(String value) {
  final trimmed = value.trim();
  if (trimmed.contains('@')) return isValidEmail(trimmed) ? trimmed : null;
  return normalizeNepaliPhone(trimmed);
}

/// Single "Phone or email" field shared by sign-in and forgot password.
class IdentifierField extends StatelessWidget {
  const IdentifierField({
    super.key,
    required this.controller,
    this.onChanged,
    this.autofocus = false,
    this.readOnly = false,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: controller,
      label: 'Phone or email',
      hint: '98XXXXXXXX or you@example.com',
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.username],
      autofocus: autofocus,
      readOnly: readOnly,
      onChanged: onChanged,
    );
  }
}

/// Phone field with the +977 prefix, shared by the auth screens.
class NepaliPhoneField extends StatelessWidget {
  const NepaliPhoneField({
    super.key,
    required this.controller,
    this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: controller,
      label: 'Phone number',
      hint: '98XXXXXXXX',
      keyboardType: TextInputType.phone,
      autofocus: autofocus,
      onChanged: onChanged,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
      ],
      maxLength: 10,
      helperText: '10 digits, starting with 98, 97, or 96',
      prefix: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _kCountryCode,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.colors.text,
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              height: 18,
              child: VerticalDivider(color: context.colors.border),
            ),
          ],
        ),
      ),
    );
  }
}

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

/// Identifier-first sign-in: one "Phone or email" field, then
/// `POST /auth/identify` decides between a password, an emailed/SMS code,
/// signup, or a "contact support" message.
class _SignInPageState extends ConsumerState<SignInPage> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;

  /// Set once identify says PASSWORD; the identifier is then locked.
  IdentifyResult? _passwordStep;
  String? _noChannelMessage;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? get _identifier => normalizeIdentifier(_identifierController.text);

  bool get _isValid => _passwordStep != null
      ? _passwordController.text.isNotEmpty
      : _identifier != null;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _changeIdentifier() {
    setState(() {
      _passwordStep = null;
      _noChannelMessage = null;
      _passwordController.clear();
    });
  }

  Future<void> _submit() async {
    if (!_isValid || _submitting) return;
    setState(() {
      _submitting = true;
      _noChannelMessage = null;
    });
    try {
      if (_passwordStep != null) {
        await _signIn(_passwordStep!);
      } else {
        await _identify(_identifier!);
      }
    } catch (e) {
      _snack(
        e is ApiException ? e.message : 'Something went wrong. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _identify(String identifier) async {
    final result = await ref.read(authRepositoryProvider).identify(identifier);
    if (!mounted) return;
    switch (result.next) {
      case IdentifyNext.password:
        setState(() => _passwordStep = result);
      case IdentifyNext.otpSent:
        context.push(
          '/sign-in/code',
          extra: CodeVerifyArgs(
            destination: result.destination ?? identifier,
            resend: (ref) async {
              final again = await ref
                  .read(authRepositoryProvider)
                  .identify(identifier);
              if (again.next != IdentifyNext.otpSent) {
                throw ApiException(
                  again.message ?? 'Could not resend the code.',
                );
              }
            },
            verify: (ref, code) => ref
                .read(authControllerProvider.notifier)
                .identifyVerify(identifier: identifier, code: code),
          ),
        );
      case IdentifyNext.signup:
        context.push('/sign-in/signup', extra: result);
      case IdentifyNext.noChannel:
        setState(
          () => _noChannelMessage =
              result.message ??
              "This account can't receive a sign-in code. Contact support "
                  'and ask an admin to set a password for you.',
        );
    }
  }

  Future<void> _signIn(IdentifyResult step) async {
    final identifier = _identifier!;
    await ref
        .read(authControllerProvider.notifier)
        .signInWithPassword(
          phoneNumber: step.identifierIsEmail ? null : identifier,
          email: step.identifierIsEmail ? identifier : null,
          password: _passwordController.text,
        );
    // The router redirect takes over once AuthController updates its state.
  }

  @override
  Widget build(BuildContext context) {
    final passwordStep = _passwordStep;
    final noChannel = _noChannelMessage;
    return Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const PendingOfferBanner(),
                      Text(
                        'Sign in',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        passwordStep != null
                            ? 'Enter your password to continue.'
                            : 'Enter your phone number or email. New here? '
                                  "We'll help you create an account.",
                        style: TextStyle(
                          color: context.colors.textMuted,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 24),
                      IdentifierField(
                        controller: _identifierController,
                        autofocus: true,
                        readOnly: passwordStep != null || _submitting,
                        onChanged: (_) => setState(() {
                          _noChannelMessage = null;
                        }),
                      ),
                      if (passwordStep != null) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _submitting ? null : _changeIdentifier,
                            child: const Text('Change'),
                          ),
                        ),
                        PasswordField(
                          controller: _passwordController,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => context.push(
                              '/sign-in/forgot',
                              extra: _identifier,
                            ),
                            child: const Text('Forgot password?'),
                          ),
                        ),
                      ],
                      if (noChannel != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            noChannel,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: passwordStep != null ? 'Sign in' : 'Continue',
              enabled: _isValid,
              loading: _submitting,
              onPressed: _submit,
            ),
            if (passwordStep == null) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () =>
                      context.push('/sign-in/forgot', extra: _identifier),
                  child: const Text('Forgot password?'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
