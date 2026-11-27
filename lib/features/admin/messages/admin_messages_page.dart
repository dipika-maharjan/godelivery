import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/broadcasts_repository.dart';
import '../../../models/broadcast.dart';
import 'compose_message_page.dart';

/// Log of admin broadcasts (custom push + bulk SMS) with a compose button.
class AdminMessagesPage extends ConsumerStatefulWidget {
  const AdminMessagesPage({super.key});

  @override
  ConsumerState<AdminMessagesPage> createState() => _AdminMessagesPageState();
}

class _AdminMessagesPageState extends ConsumerState<AdminMessagesPage> {
  List<Broadcast>? _items;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final page = await ref.read(broadcastsRepositoryProvider).list();
      if (!mounted) return;
      setState(() {
        _items = page.data;
        _error = null;
      });
      // Keep refreshing while something is still going out.
      _poll?.cancel();
      if (page.data.any((b) => b.status == 'SENDING')) {
        _poll = Timer(const Duration(seconds: 3), _load);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : 'Could not load messages.');
    }
  }

  Future<void> _compose() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ComposeMessagePage()),
    );
    if (sent == true) _load();
  }

  Future<void> _delete(Broadcast b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from log?'),
        content: const Text('Notifications already sent stay with the recipients.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(broadcastsRepositoryProvider).delete(b.id);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Could not remove.')),
      );
    }
  }

  Color _statusColor(String status) => switch (status) {
        'SENT' => AppColors.success,
        'FAILED' => AppColors.danger,
        'PARTIAL' => Colors.orange,
        _ => context.colors.textMuted,
      };

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _compose,
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        icon: const Icon(LucideIcons.send),
        label: const Text('New message'),
      ),
      body: _error != null && items == null
          ? Center(child: Text(_error!))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 120),
                            Icon(LucideIcons.megaphone, size: 40, color: context.colors.textMuted),
                            const SizedBox(height: 12),
                            Center(
                              child: Text(
                                'Nothing sent yet',
                                style: TextStyle(color: context.colors.textMuted),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final b = items[i];
                            final audience = b.audience == BroadcastAudience.specificUsers
                                ? '${b.userCount} user(s)${b.extraPhoneCount > 0 ? ' + ${b.extraPhoneCount} number(s)' : ''}'
                                : b.audience.label;
                            return Container(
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
                                          b.title,
                                          style: const TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      Text(
                                        b.status,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: _statusColor(b.status),
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: Icon(LucideIcons.trash2, size: 16, color: context.colors.textMuted),
                                        onPressed: () => _delete(b),
                                      ),
                                    ],
                                  ),
                                  Text(b.body, maxLines: 3, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 8),
                                  Text(
                                    [
                                      audience,
                                      if (b.sendPush) 'Push: ${b.pushDevices} device(s)',
                                      if (b.sendSms) 'SMS: ${b.smsSent} sent${b.smsFailed > 0 ? ', ${b.smsFailed} failed' : ''}',
                                    ].join(' · '),
                                    style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                                  ),
                                  Text(
                                    '${MaterialLocalizations.of(context).formatShortDate(b.createdAt.toLocal())} '
                                    '${TimeOfDay.fromDateTime(b.createdAt.toLocal()).format(context)}'
                                    '${b.sentByName != null ? ' · ${b.sentByName}' : ''}',
                                    style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                                  ),
                                  if (b.error != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        b.error!,
                                        style: const TextStyle(fontSize: 12, color: AppColors.danger),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
