import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/admin_access_repository.dart';
import '../../../data/admin_users_repository.dart';
import '../../../data/api_keys_repository.dart';
import '../../../models/api_key.dart';
import '../../../widgets/app_text_field.dart';
import '../users/admin_user_detail_page.dart';

typedef PartnerTokenFilter = ({String? userId, String? q, String? status});

final adminPartnerTokensProvider = FutureProvider.autoDispose.family<List<AdminApiKey>, PartnerTokenFilter>((ref, f) {
  return ref.watch(apiKeysRepositoryProvider).adminList(userId: f.userId, q: f.q, status: f.status);
});

const _allScopes = ['orders:write', 'orders:read', 'tracking:read'];

void _snack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Name/scopes/expiry dialog, create the token for [userId] (or the account of
/// [partnerId]), then show the secret once with a copy button. Returns true
/// when a token was created.
Future<bool> createPartnerToken(BuildContext context, WidgetRef ref, String? userId, {String? partnerId}) async {
  final input = await showDialog<_NewToken>(context: context, builder: (_) => const _NewTokenDialog());
  if (input == null || !context.mounted) return false;
  try {
    final created = await ref
        .read(apiKeysRepositoryProvider)
        .adminCreate(userId: partnerId == null ? userId : null, partnerId: partnerId, name: input.name, scopes: input.scopes, expiresAt: input.expiresAt);
    if (!context.mounted) return true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Save this secret now'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This is shown only once and cannot be retrieved again.'),
            const SizedBox(height: 12),
            SelectableText(created.secret, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: created.secret));
              _snack(context, 'Copied to clipboard.');
            },
            icon: const Icon(LucideIcons.copy, size: 16),
            label: const Text('Copy'),
          ),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
        ],
      ),
    );
    return true;
  } catch (e) {
    if (context.mounted) _snack(context, e is ApiException ? e.message : 'Could not create the token.');
    return false;
  }
}

Future<bool> _revoke(BuildContext context, WidgetRef ref, AdminApiKey key) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Revoke this token?'),
      content: Text('"${key.name}" will stop working immediately.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Revoke', style: TextStyle(color: AppColors.danger)),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await ref.read(apiKeysRepositoryProvider).adminRevoke(key.id);
    return true;
  } catch (e) {
    if (context.mounted) _snack(context, e is ApiException ? e.message : 'Could not revoke the token.');
    return false;
  }
}

class _NewToken {
  const _NewToken(this.name, this.scopes, this.expiresAt);

  final String name;
  final List<String> scopes;
  final DateTime? expiresAt;
}

class _NewTokenDialog extends StatefulWidget {
  const _NewTokenDialog();

  @override
  State<_NewTokenDialog> createState() => _NewTokenDialogState();
}

class _NewTokenDialogState extends State<_NewTokenDialog> {
  final _name = TextEditingController();
  final _scopes = {..._allScopes};
  DateTime? _expiresAt;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
      initialDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _expiresAt = DateTime(picked.year, picked.month, picked.day, 23, 59));
  }

  @override
  Widget build(BuildContext context) {
    final valid = _name.text.trim().isNotEmpty && _scopes.isNotEmpty;
    return AlertDialog(
      title: const Text('New partner API token'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextField(
              controller: _name,
              label: 'Name',
              hint: 'e.g. Warehouse integration',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            for (final s in _allScopes)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(s),
                value: _scopes.contains(s),
                onChanged: (v) => setState(() => v == true ? _scopes.add(s) : _scopes.remove(s)),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(LucideIcons.calendarClock, size: 18),
              title: Text(_expiresAt == null ? 'No expiry' : 'Expires ${formatDateTime(_expiresAt)}'),
              trailing: _expiresAt == null
                  ? null
                  : IconButton(icon: const Icon(LucideIcons.x, size: 16), onPressed: () => setState(() => _expiresAt = null)),
              onTap: _pickExpiry,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: valid
              ? () => Navigator.of(context).pop(
                  _NewToken(_name.text.trim(), _allScopes.where(_scopes.contains).toList(), _expiresAt),
                )
              : null,
          child: const Text('Create'),
        ),
      ],
    );
  }
}

/// One token row; shows the owner when [showUser].
class PartnerTokenTile extends ConsumerWidget {
  const PartnerTokenTile({super.key, required this.token, this.showUser = false, this.onChanged});

  final AdminApiKey token;
  final bool showUser;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(adminAccessProvider).value;
    final canRevoke = access == null || access.can('api_keys:delete');
    final status = token.isRevoked
        ? ('Revoked', AppColors.danger)
        : token.isExpired
        ? ('Expired', context.colors.textMuted)
        : ('Active', AppColors.primary);
    final muted = TextStyle(fontSize: 12, color: context.colors.textMuted);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(token.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      status.$1,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: status.$2),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('${token.keyPrefix}… · ${token.scopes.join(', ')}', style: muted),
                if (showUser && token.partnerName != null)
                  Text(
                    'Partner · ${token.partnerName}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                if (showUser)
                  InkWell(
                    onTap: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute(builder: (_) => AdminUserDetailPage(userId: token.userId))),
                    child: Text(
                      [token.userShopName ?? token.userName, ?token.userPhone].join(' · '),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primary),
                    ),
                  ),
                Text('Created ${formatDateTime(token.createdAt)} · ${token.orderCount} orders', style: muted),
                Text('Last used ${formatDateTime(token.lastUsedAt, fallback: 'never')}', style: muted),
                if (token.expiresAt != null) Text('Expires ${formatDateTime(token.expiresAt)}', style: muted),
                if (token.revokedAt != null) Text('Revoked ${formatDateTime(token.revokedAt)}', style: muted),
              ],
            ),
          ),
          if (!token.isRevoked && canRevoke)
            IconButton(
              tooltip: 'Revoke',
              icon: const Icon(LucideIcons.ban, size: 18, color: AppColors.danger),
              onPressed: () async {
                if (await _revoke(context, ref, token)) onChanged?.call();
              },
            ),
        ],
      ),
    );
  }
}

/// Partner tokens of one account, for the admin user detail page.
class PartnerTokensSection extends ConsumerWidget {
  const PartnerTokensSection({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(adminAccessProvider).value;
    if (access != null && !access.can('api_keys:read')) return const SizedBox.shrink();
    final PartnerTokenFilter filter = (userId: userId, q: null, status: null);
    final tokens = ref.watch(adminPartnerTokensProvider(filter));
    void reload() => ref.invalidate(adminPartnerTokensProvider(filter));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Partner API tokens', style: Theme.of(context).textTheme.titleMedium)),
            if (access == null || access.can('api_keys:create'))
              TextButton.icon(
                onPressed: () async {
                  if (await createPartnerToken(context, ref, userId)) reload();
                },
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('New token'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        tokens.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Text(
            e is ApiException ? e.message : 'Could not load tokens.',
            style: TextStyle(color: context.colors.textMuted),
          ),
          data: (list) => list.isEmpty
              ? Text('No tokens yet.', style: TextStyle(color: context.colors.textMuted, fontSize: 13))
              : Column(
                  children: [for (final t in list) PartnerTokenTile(token: t, onChanged: reload)],
                ),
        ),
      ],
    );
  }
}

/// All partner tokens across accounts, with search and status filter.
/// New tokens are created from an account's page (they need its user).
class AdminPartnerTokensPage extends ConsumerStatefulWidget {
  const AdminPartnerTokensPage({super.key});

  @override
  ConsumerState<AdminPartnerTokensPage> createState() => _AdminPartnerTokensPageState();
}

class _AdminPartnerTokensPageState extends ConsumerState<AdminPartnerTokensPage> {
  final _search = TextEditingController();
  String _q = '';
  String? _status = 'active';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PartnerTokenFilter filter = (userId: null, q: _q.isEmpty ? null : _q, status: _status);
    final tokens = ref.watch(adminPartnerTokensProvider(filter));
    final access = ref.watch(adminAccessProvider).value;
    final canCreate = access == null || access.can('api_keys:create');
    return Scaffold(
      appBar: AppBar(title: const Text('Partner API tokens')),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () async {
                final target = await showModalBottomSheet<_TokenTarget>(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => const _TokenTargetSheet(),
                );
                if (target == null || !context.mounted) return;
                if (await createPartnerToken(context, ref, target.userId, partnerId: target.partnerId)) {
                  ref.invalidate(adminPartnerTokensProvider);
                }
              },
              icon: const Icon(LucideIcons.keyRound, size: 18),
              label: const Text('New token'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminPartnerTokensProvider(filter).future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: 'Search name, prefix, user…',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onSubmitted: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final (value, label) in const [
                  (null, 'All'),
                  ('active', 'Active'),
                  ('revoked', 'Revoked'),
                  ('expired', 'Expired'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _status == value,
                    onSelected: (_) => setState(() => _status = value),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            tokens.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Center(child: Text(e is ApiException ? e.message : 'Could not load tokens.')),
              data: (list) => list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text('No tokens.', style: TextStyle(color: context.colors.textMuted)),
                      ),
                    )
                  : Column(
                      children: [
                        for (final t in list)
                          PartnerTokenTile(
                            token: t,
                            showUser: true,
                            onChanged: () => ref.invalidate(adminPartnerTokensProvider(filter)),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _TokenTarget = ({String? userId, String? partnerId});

final _partnerOptionsProvider = FutureProvider.autoDispose<List<PartnerOption>>((ref) {
  return ref.watch(apiKeysRepositoryProvider).adminPartners();
});

/// Pick who a new token is for: a partner, or any account by search.
class _TokenTargetSheet extends ConsumerStatefulWidget {
  const _TokenTargetSheet();

  @override
  ConsumerState<_TokenTargetSheet> createState() => _TokenTargetSheetState();
}

class _TokenTargetSheetState extends ConsumerState<_TokenTargetSheet> {
  bool _partners = true;
  final _search = TextEditingController();
  List<({String id, String title, String subtitle})> _users = const [];
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _searchUsers(String q) async {
    if (q.trim().length < 2) return;
    setState(() => _searching = true);
    try {
      final page = await ref.read(adminUsersRepositoryProvider).listAll(search: q.trim(), pageSize: 20);
      if (!mounted) return;
      setState(() {
        _users = [
          for (final u in page.data)
            (id: u.id, title: u.shopName ?? u.name, subtitle: [u.name, u.phoneNumber].join(' · ')),
        ];
      });
    } catch (e) {
      if (mounted) _snack(context, e is ApiException ? e.message : 'Search failed.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.colors.textMuted, fontSize: 13);
    final partners = ref.watch(_partnerOptionsProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Who is the token for?', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Partner')),
                ButtonSegment(value: false, label: Text('Any account')),
              ],
              selected: {_partners},
              onSelectionChanged: (v) => setState(() => _partners = v.first),
            ),
            const SizedBox(height: 12),
            if (_partners)
              Expanded(
                child: partners.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text(e is ApiException ? e.message : 'Could not load partners.', style: muted),
                  data: (list) => list.isEmpty
                      ? Text('No partners yet. Add one on the web admin under Partners, or pick Any account.', style: muted)
                      : ListView(
                          children: [
                            for (final p in list)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                enabled: p.isActive,
                                leading: const Icon(LucideIcons.handshake, size: 20),
                                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text(p.isActive ? p.phoneNumber : '${p.phoneNumber} · switched off'),
                                onTap: () => Navigator.of(context).pop<_TokenTarget>((userId: null, partnerId: p.id)),
                              ),
                          ],
                        ),
                ),
              )
            else ...[
              TextField(
                controller: _search,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  hintText: 'Name, phone, email or shop',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onSubmitted: _searchUsers,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _searching
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        children: [
                          for (final u in _users)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(LucideIcons.user, size: 20),
                              title: Text(u.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(u.subtitle),
                              onTap: () => Navigator.of(context).pop<_TokenTarget>((userId: u.id, partnerId: null)),
                            ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
