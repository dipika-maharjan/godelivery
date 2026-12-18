import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/auth_repository.dart';
import '../../models/auth.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/password_field.dart';
import '../../widgets/primary_button.dart';

/// "Change password" when the account has one, otherwise "Set password"
/// (decided by `GET /auth/session`'s `hasPassword`). Used by customers,
/// riders and admins.
class PasswordPage extends ConsumerWidget {
  const PasswordPage({super.key});

  /// Tile label for settings screens.
  static String labelFor(AsyncValue<SessionInfo> info) {
    final hasPassword = info.value?.hasPassword;
    if (hasPassword == null) return 'Password';
    return hasPassword ? 'Change password' : 'Set password';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(sessionInfoProvider);
    return Scaffold(
      appBar: AppBar(title: Text(labelFor(info))),
      body: SafeArea(
        child: info.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    e is ApiException ? e.message : "Couldn't load your account.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.colors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => ref.invalidate(sessionInfoProvider),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
          data: (data) => _PasswordForm(hasPassword: data.hasPassword),
        ),
      ),
    );
  }
}

class _PasswordForm extends ConsumerStatefulWidget {
  const _PasswordForm({required this.hasPassword});

  final bool hasPassword;

  @override
  ConsumerState<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends ConsumerState<_PasswordForm> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _signOutOthers = false;
  bool _submitting = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? get _error {
    final password = _newController.text;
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
      (!widget.hasPassword || _currentController.text.isNotEmpty) &&
      newPasswordError(_newController.text) == null &&
      _confirmController.text == _newController.text;

  Future<void> _submit() async {
    if (!_isValid || _submitting) return;
    setState(() => _submitting = true);
    final repo = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (widget.hasPassword) {
        await repo.changePassword(
          currentPassword: _currentController.text,
          newPassword: _newController.text,
          signOutOtherDevices: _signOutOthers,
        );
      } else {
        await repo.setPassword(_newController.text);
      }
      ref.invalidate(sessionInfoProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.hasPassword ? 'Password changed.' : 'Password set.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'Could not save your password.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(
          widget.hasPassword
              ? 'Enter your current password, then choose a new one.'
              : 'Add a password so you can sign in with your phone number or '
                    'email without waiting for a code.',
          style: TextStyle(color: context.colors.textMuted, fontSize: 13.5),
        ),
        const SizedBox(height: 20),
        if (widget.hasPassword) ...[
          PasswordField(
            controller: _currentController,
            label: 'Current password',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
        ],
        PasswordField(
          controller: _newController,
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
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error,
            style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
          ),
        ],
        if (widget.hasPassword) ...[
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _signOutOthers,
            onChanged: (v) => setState(() => _signOutOthers = v ?? false),
            title: const Text('Sign out of other devices'),
          ),
        ],
        const SizedBox(height: 24),
        PrimaryButton(
          label: widget.hasPassword ? 'Change password' : 'Set password',
          enabled: _isValid,
          loading: _submitting,
          onPressed: _submit,
        ),
      ],
    );
  }
}
