import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:otp_autofill/otp_autofill.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/otp_box_input.dart';
import '../../widgets/primary_button.dart';

const _otpLength = 6;
const _resendCooldownSeconds = 30;

/// What the code page verifies: sign-in of a password-less account
/// (`/auth/identify/verify`) or a new signup (`/auth/signup/verify`).
class CodeVerifyArgs {
  const CodeVerifyArgs({
    required this.destination,
    required this.resend,
    required this.verify,
    this.title = 'Enter code',
  });

  final String title;

  /// Where the code went, e.g. a masked email.
  final String destination;

  /// Sends a fresh code (the server enforces its own 30 s wait).
  final Future<void> Function(WidgetRef ref) resend;

  /// Verifies [code]; on success AuthController updates and the router
  /// moves on (home, set password, or signup details).
  final Future<void> Function(WidgetRef ref, String code) verify;
}

class OtpVerifyPage extends ConsumerStatefulWidget {
  const OtpVerifyPage({super.key, required this.args});

  final CodeVerifyArgs args;

  @override
  ConsumerState<OtpVerifyPage> createState() => _OtpVerifyPageState();
}

class _OtpVerifyPageState extends ConsumerState<OtpVerifyPage> {
  final _otpBoxKey = GlobalKey<OtpBoxInputState>();
  String _code = '';
  bool _submitting = false;
  bool _resending = false;
  int _cooldown = _resendCooldownSeconds;
  Timer? _timer;

  late final _otpInteractor = OTPInteractor();
  late final _otpAutoFillController = OTPTextEditController(
    codeLength: _otpLength,
    otpInteractor: _otpInteractor,
    onCodeReceive: (code) {
      _otpBoxKey.currentState?.setCode(code);
      setState(() => _code = code);
    },
  );

  @override
  void initState() {
    super.initState();
    _startCooldown();
    _listenForIncomingCode();
  }

  void _listenForIncomingCode() {
    // The SMS User Consent API this drives is Android-only; on iOS the
    // package's own code still runs its listen call but against an empty
    // futures list, whose `.first` throws an unhandled "no element" error.
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final codePattern = RegExp('\\d{$_otpLength}');
    _otpAutoFillController.startListenUserConsent(
      (code) => codePattern.firstMatch(code ?? '')?.group(0) ?? '',
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpAutoFillController.stopListen();
    super.dispose();
  }

  void _startCooldown() {
    _cooldown = _resendCooldownSeconds;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldown <= 1) {
        timer.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown -= 1);
      }
    });
  }

  Future<void> _resend() async {
    if (_resending || _cooldown > 0) return;
    setState(() => _resending = true);
    try {
      await widget.args.resend(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Code resent.')));
      _startCooldown();
      _listenForIncomingCode();
    } catch (e) {
      final message = e is ApiException
          ? e.message
          : 'Could not resend the code.';
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _verify() async {
    if (_code.length != _otpLength || _submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.args.verify(ref, _code);
      // AuthController stores the session token either way. On LOGIN it sets
      // the authenticated state and the router sends us home (or to set a
      // password); on SIGNUP_REQUIRED it redirects to /sign-in/details.
    } catch (e) {
      final message = e is ApiException
          ? e.message
          : 'Invalid code, please try again.';
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.args.title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'We sent a $_otpLength-digit code to ${widget.args.destination}.',
              style: TextStyle(color: context.colors.textMuted, fontSize: 13.5),
            ),
            const SizedBox(height: 32),
            OtpBoxInput(
              key: _otpBoxKey,
              length: _otpLength,
              onChanged: (value) => setState(() => _code = value),
            ),
            const SizedBox(height: 20),
            Center(
              child: TextButton(
                onPressed: _cooldown > 0 ? null : _resend,
                child: Text(
                  _resending
                      ? 'Resending…'
                      : _cooldown > 0
                      ? 'Resend code in ${_cooldown}s'
                      : 'Resend code',
                ),
              ),
            ),
            const Spacer(),
            PrimaryButton(
              label: 'Verify',
              enabled: _code.length == _otpLength,
              loading: _submitting,
              onPressed: _verify,
            ),
          ],
        ),
      ),
    );
  }
}
