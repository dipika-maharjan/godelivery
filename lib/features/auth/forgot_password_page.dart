import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/auth_repository.dart';
import '../../widgets/otp_box_input.dart';
import '../../widgets/password_field.dart';
import '../../widgets/primary_button.dart';
import 'sign_in_page.dart';

const _otpLength = 6;

/// Forgot password: phone or email → `/auth/password/forgot-code` sends a
/// code (by email, or SMS when the server has it) → [ResetPasswordPage].
class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key, this.initialIdentifier});

  final String? initialIdentifier;

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  late final _identifierController = TextEditingController(
    text: widget.initialIdentifier ?? '',
  );
  bool _submitting = false;

  @override
  void dispose() {
    _identifierController.dispose();
    super.dispose();
  }

  String? get _identifier => normalizeIdentifier(_identifierController.text);

  Future<void> _submit() async {
    final identifier = _identifier;
    if (identifier == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(authRepositoryProvider).forgotPasswordCode(identifier);
      if (!mounted) return;
      context.push('/sign-in/reset', extra: identifier);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'Something went wrong. Try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                      'Forgot password',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Enter your phone number or email. We'll send a code "
                      'to reset your password.',
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    IdentifierField(
                      controller: _identifierController,
                      autofocus: _identifierController.text.isEmpty,
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Send code',
              enabled: _identifier != null,
              loading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// Enter the emailed/SMS code plus a new password. On success all sessions are
/// revoked and the user signs in again.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key, required this.identifier});

  /// Normalised phone number or email the code was sent for.
  final String identifier;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  String _code = '';
  bool _submitting = false;
  bool _resending = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? get _passwordError {
    final password = _passwordController.text;
    if (password.isEmpty) return null;
    final error = newPasswordError(password);
    if (error != null) return error;
    if (_confirmController.text.isNotEmpty &&
        _confirmController.text != password) {
      return "Passwords don't match.";
    }
    return null;
  }

  bool get _isValid =>
      _code.length == _otpLength &&
      newPasswordError(_passwordController.text) == null &&
      _confirmController.text == _passwordController.text;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _resend() async {
    if (_resending) return;
    setState(() => _resending = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .forgotPasswordCode(widget.identifier);
      _snack('Code resent.');
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Could not resend the code.');
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _submit() async {
    if (!_isValid || _submitting) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPasswordWithCode(
            identifier: widget.identifier,
            code: _code,
            newPassword: _passwordController.text,
          );
      if (!mounted) return;
      _snack('Password reset. Sign in with your new password.');
      context.go('/sign-in');
    } catch (e) {
      _snack(
        e is ApiException ? e.message : 'Could not reset your password.',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final passwordError = _passwordError;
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
                      'Reset password',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'If ${widget.identifier} has an account, we sent a '
                      '$_otpLength-digit code to its email (or phone).',
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    OtpBoxInput(
                      length: _otpLength,
                      onChanged: (value) => setState(() => _code = value),
                    ),
                    Center(
                      child: TextButton(
                        onPressed: _resending ? null : _resend,
                        child: Text(_resending ? 'Resending…' : 'Resend code'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    PasswordField(
                      controller: _passwordController,
                      label: 'New password',
                      isNewPassword: true,
                      helperText: 'At least $kMinPasswordLength characters',
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    PasswordField(
                      controller: _confirmController,
                      label: 'Confirm new password',
                      isNewPassword: true,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (passwordError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        passwordError,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Reset password',
              enabled: _isValid,
              loading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
