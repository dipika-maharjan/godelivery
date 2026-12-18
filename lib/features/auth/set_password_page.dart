import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/password_field.dart';
import '../../widgets/primary_button.dart';

/// Shown after a code sign-in on an account without a password
/// (`mustSetPassword`). The router keeps the user here until it's set.
class SetPasswordPage extends ConsumerStatefulWidget {
  const SetPasswordPage({super.key});

  @override
  ConsumerState<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends ConsumerState<SetPasswordPage> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _emailController = TextEditingController();
  bool _submitting = false;

  /// Offer an email when the account has none (optional).
  bool get _askEmail {
    final email = ref.read(authControllerProvider).user?.email;
    return email == null || email.trim().isEmpty;
  }

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  String? get _emailError {
    final email = _emailController.text.trim();
    if (email.isEmpty || _emailPattern.hasMatch(email)) return null;
    return 'Enter a valid email, or leave it empty.';
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    _emailController.dispose();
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
      newPasswordError(_passwordController.text) == null &&
      _confirmController.text == _passwordController.text &&
      _emailError == null;

  Future<void> _submit() async {
    if (!_isValid || _submitting) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .setInitialPassword(
            _passwordController.text,
            email: _askEmail ? _emailController.text : null,
          );
      // The router leaves this page once mustSetPassword clears.
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'Could not set your password.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final passwordError = _passwordError;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: _submitting
                ? null
                : () => ref.read(authControllerProvider.notifier).logout(),
            child: const Text('Sign out'),
          ),
        ],
      ),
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
                      'Set your password',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Next time, sign in with your phone or email and this '
                      'password.',
                      style: TextStyle(
                        color: context.colors.textMuted,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    PasswordField(
                      controller: _passwordController,
                      label: 'New password',
                      isNewPassword: true,
                      autofocus: true,
                      helperText: 'At least $kMinPasswordLength characters',
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    PasswordField(
                      controller: _confirmController,
                      label: 'Confirm password',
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
                    if (_askEmail) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: 'Email (optional)',
                          hintText: 'you@example.com',
                          helperText:
                              'For receipts and to sign in or reset your password by email.',
                          errorText: _emailError,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Save password',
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
