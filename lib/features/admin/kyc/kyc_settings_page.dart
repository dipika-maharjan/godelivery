import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/kyc_repository.dart';
import '../../../models/kyc.dart';

/// Global KYC order rule (`/kyc/settings`): applies to every customer
/// without their own rule.
class KycSettingsPage extends ConsumerWidget {
  const KycSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(kycSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Global order rule')),
      body: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e is ApiException ? e.message : 'Could not load settings.')),
        data: (s) => _Form(settings: s),
      ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.settings});

  final KycSettings settings;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late String _mode = widget.settings.orderMode;
  late String _period = widget.settings.limitPeriod;
  late final _limit = TextEditingController(text: '${widget.settings.orderLimit}');
  late final _message = TextEditingController(text: widget.settings.blockMessage ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _limit.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(kycRepositoryProvider).updateSettings(
        orderMode: _mode,
        orderLimit: int.tryParse(_limit.text) ?? 0,
        limitPeriod: _period,
        blockMessage: _message.text.trim().isEmpty ? null : _message.text.trim(),
      );
      ref.invalidate(kycSettingsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved.')));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not save.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Applies to customers without their own rule. Set a per-user rule from a KYC record.',
          style: TextStyle(color: context.colors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        RadioGroup<String>(
          groupValue: _mode,
          onChanged: (v) => setState(() => _mode = v ?? _mode),
          child: Column(
            children: [
              for (final m in kycOrderModes)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: m,
                  title: Text(kycOrderModeLabel(m)),
                  subtitle: Text(switch (m) {
                    'OFF' => 'Anyone can create orders.',
                    'REQUIRE_VERIFIED' => 'Only KYC-verified customers can create orders.',
                    _ => 'Unverified customers get a limited number of orders.',
                  }),
                ),
            ],
          ),
        ),
        if (_mode == 'LIMIT_UNVERIFIED')
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _limit,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Max orders while unverified'),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _period,
                items: [for (final p in kycLimitPeriods) DropdownMenuItem(value: p, child: Text(kycPeriodLabel(p)))],
                onChanged: (v) => setState(() => _period = v ?? _period),
              ),
            ],
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _message,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Block message (optional)',
            helperText: 'Shown to customers who cannot create orders.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save')),
      ],
    );
  }
}
