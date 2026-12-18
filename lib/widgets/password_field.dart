import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import 'app_text_field.dart';

/// Server-side password limits (`/auth/*` password fields).
const kMinPasswordLength = 8;
const kMaxPasswordLength = 128;

/// Null when [value] is an acceptable new password, otherwise why not.
String? newPasswordError(String value) {
  if (value.length < kMinPasswordLength) {
    return 'Use at least $kMinPasswordLength characters.';
  }
  if (value.length > kMaxPasswordLength) {
    return 'Use at most $kMaxPasswordLength characters.';
  }
  return null;
}

/// [AppTextField] with obscured text and a show/hide toggle.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.hint,
    this.helperText,
    this.onChanged,
    this.isNewPassword = false,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helperText;
  final ValueChanged<String>? onChanged;
  final bool isNewPassword;
  final bool autofocus;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: widget.controller,
      label: widget.label,
      hint: widget.hint,
      helperText: widget.helperText,
      onChanged: widget.onChanged,
      autofocus: widget.autofocus,
      obscureText: _obscured,
      keyboardType: TextInputType.visiblePassword,
      maxLength: kMaxPasswordLength,
      autofillHints: [
        widget.isNewPassword ? AutofillHints.newPassword : AutofillHints.password,
      ],
      suffix: IconButton(
        onPressed: () => setState(() => _obscured = !_obscured),
        icon: Icon(
          _obscured ? LucideIcons.eye : LucideIcons.eyeOff,
          size: 18,
          color: context.colors.textMuted,
        ),
        tooltip: _obscured ? 'Show password' : 'Hide password',
      ),
    );
  }
}
