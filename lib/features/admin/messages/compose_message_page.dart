import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/admin_users_repository.dart';
import '../../../data/broadcasts_repository.dart';
import '../../../models/admin_user.dart';
import '../../../models/broadcast.dart';
import '../../../models/user.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/primary_button.dart';

/// Compose a custom push notification and/or bulk SMS. Pops `true` once sent.
class ComposeMessagePage extends ConsumerStatefulWidget {
  const ComposeMessagePage({super.key});

  @override
  ConsumerState<ComposeMessagePage> createState() => _ComposeMessagePageState();
}

class _ComposeMessagePageState extends ConsumerState<ComposeMessagePage> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _sms = TextEditingController();
  final _link = TextEditingController();
  final _phones = TextEditingController();
  final _search = TextEditingController();

  BroadcastAudience _audience = BroadcastAudience.riders;
  bool _sendPush = true;
  bool _sendSms = false;
  bool _sending = false;
  BroadcastPreview? _preview;

  UserRole? _roleFilter = UserRole.rider;
  List<AdminUserSummary> _results = const [];
  final Map<String, AdminUserSummary> _selected = {};
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_title, _body, _sms, _link, _phones, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPreview() async {
    if (_audience == BroadcastAudience.specificUsers) {
      setState(() => _preview = null);
      _runSearch();
      return;
    }
    final audience = _audience;
    try {
      final p = await ref.read(broadcastsRepositoryProvider).preview(audience);
      if (mounted && audience == _audience) setState(() => _preview = p);
    } catch (_) {}
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _runSearch);
  }

  Future<void> _runSearch() async {
    try {
      final page = await ref.read(adminUsersRepositoryProvider).listAll(
            pageSize: 20,
            role: _roleFilter,
            search: _search.text.trim(),
          );
      if (mounted) setState(() => _results = page.data);
    } catch (_) {}
  }

  List<String> get _extraPhones => _phones.text
      .split(RegExp(r'[\s,;]+'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  int get _recipientCount => _audience == BroadcastAudience.specificUsers
      ? _selected.length + (_sendSms ? _extraPhones.length : 0)
      : (_preview?.recipients ?? 0);

  Future<void> _send() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || body.isEmpty) {
      _snack('Title and message are required.');
      return;
    }
    if (!_sendPush && !_sendSms) {
      _snack('Turn on push or SMS.');
      return;
    }
    if (_recipientCount == 0) {
      _snack('No recipients.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send message?'),
        content: Text(
          'Send "$title" to $_recipientCount recipient(s) (${_audience.label})'
          '${_sendSms ? ', including SMS (billed)' : ''}?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Send')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _sending = true);
    try {
      await ref.read(broadcastsRepositoryProvider).send(
            title: title,
            body: body,
            audience: _audience,
            sendPush: _sendPush,
            sendSms: _sendSms,
            smsText: _sendSms ? _sms.text.trim() : null,
            link: _link.text.trim(),
            userIds: _selected.keys.toList(),
            extraPhones: _sendSms ? _extraPhones : const [],
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack(e is ApiException ? e.message : 'Could not send.');
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Widget _audienceChip(BroadcastAudience a) {
    final on = a == _audience;
    return ChoiceChip(
      label: Text(a.label),
      selected: on,
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: on ? AppColors.onPrimary : context.colors.text,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) {
        setState(() => _audience = a);
        _loadPreview();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final smsBody = _sms.text.trim().isNotEmpty ? _sms.text.trim() : _body.text.trim();
    final unicode = RegExp(r'[^\x00-\x7F]').hasMatch(smsBody);
    final single = unicode ? 70 : 160;
    final multi = unicode ? 67 : 153;
    final parts = smsBody.isEmpty
        ? 0
        : smsBody.length <= single
            ? 1
            : (smsBody.length / multi).ceil();

    return Scaffold(
      appBar: AppBar(title: const Text('New message')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text('Send to', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: BroadcastAudience.values.map(_audienceChip).toList(),
            ),
            const SizedBox(height: 6),
            Text(
              _audience.hint,
              style: TextStyle(fontSize: 12, color: context.colors.textMuted),
            ),
            if (_preview != null)
              Text(
                'Reaches ${_preview!.recipients} account(s); ${_preview!.withPush} with push enabled.',
                style: TextStyle(fontSize: 12, color: context.colors.textMuted),
              ),
            if (_audience == BroadcastAudience.specificUsers) ...[
              const SizedBox(height: 12),
              AppTextField(
                controller: _search,
                hint: 'Search name, phone, shop…',
                prefix: const Icon(LucideIcons.search, size: 18),
                onChanged: _onSearchChanged,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final (role, label) in [
                    (UserRole.rider, 'Riders'),
                    (UserRole.customer, 'Customers'),
                    (UserRole.admin, 'Staff'),
                    (null, 'All'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _roleFilter == role,
                      onSelected: (_) {
                        setState(() => _roleFilter = role);
                        _runSearch();
                      },
                    ),
                ],
              ),
              if (_selected.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _selected.values
                      .map((u) => InputChip(
                            label: Text(u.name),
                            onDeleted: () => setState(() => _selected.remove(u.id)),
                          ))
                      .toList(),
                ),
              ],
              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(maxHeight: 260),
                decoration: BoxDecoration(
                  border: Border.all(color: context.colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _results.isEmpty
                    ? const Padding(padding: EdgeInsets.all(14), child: Text('No matches'))
                    : ListView(
                        shrinkWrap: true,
                        children: _results
                            .map((u) => CheckboxListTile(
                                  dense: true,
                                  value: _selected.containsKey(u.id),
                                  title: Text(u.name),
                                  subtitle: Text('${u.phoneNumber} · ${u.role.name}'),
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selected[u.id] = u;
                                    } else {
                                      _selected.remove(u.id);
                                    }
                                  }),
                                ))
                            .toList(),
                      ),
              ),
              if (_sendSms) ...[
                const SizedBox(height: 12),
                AppTextField(
                  controller: _phones,
                  label: 'Extra phone numbers (SMS only)',
                  hint: '98XXXXXXXX, 98XXXXXXXX',
                  keyboardType: TextInputType.phone,
                  maxLines: 2,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ],
            const SizedBox(height: 16),
            AppTextField(controller: _title, label: 'Title', maxLength: 120),
            const SizedBox(height: 12),
            AppTextField(
              controller: _body,
              label: 'Message',
              maxLines: 4,
              maxLength: 1000,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _link,
              label: 'Link (optional)',
              hint: 'https://… opened when the push is tapped',
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Push + in-app notification'),
              value: _sendPush,
              onChanged: (v) => setState(() => _sendPush = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('SMS'),
              subtitle: const Text('Billed per message part'),
              value: _sendSms,
              onChanged: (v) => setState(() => _sendSms = v),
            ),
            if (_sendSms) ...[
              AppTextField(
                controller: _sms,
                label: 'SMS text (optional — message is used when empty)',
                maxLines: 3,
                maxLength: 640,
                onChanged: (_) => setState(() {}),
              ),
              Text(
                '${smsBody.length} chars · $parts part(s)${unicode ? ' (Unicode)' : ''} per recipient',
                style: TextStyle(fontSize: 12, color: context.colors.textMuted),
              ),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Send to $_recipientCount recipient(s)',
              loading: _sending,
              onPressed: _send,
            ),
          ],
        ),
      ),
    );
  }
}
