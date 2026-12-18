import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_access_repository.dart';
import '../../../data/admin_lists_repository.dart';
import '../../../data/contacts_repository.dart';
import '../widgets/admin_data_table.dart';
import '../../../models/contact.dart';
import '../../contacts/contact_utils.dart';
import '../../contacts/filtered_orders_page.dart';
import '../../contacts/recurring_orders_page.dart';
import '../../../core/utils/date_format.dart';

/// Admin: every saved contact with filters, numbers saved by many users, and
/// recurring shipments.
class AdminContactsPage extends ConsumerStatefulWidget {
  const AdminContactsPage({super.key, this.ownerId, this.ownerName});

  final String? ownerId;
  final String? ownerName;

  @override
  ConsumerState<AdminContactsPage> createState() => _AdminContactsPageState();
}

class _AdminContactsPageState extends ConsumerState<AdminContactsPage> {
  ContactStats? _stats;

  @override
  void initState() {
    super.initState();
    ref
        .read(contactsRepositoryProvider)
        .adminStats()
        .then((s) {
          if (mounted) setState(() => _stats = s);
        })
        .catchError((_) {});
  }

  Future<void> _lookup() async {
    final controller = TextEditingController();
    final phone = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Look up a number'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(hintText: '98XXXXXXXX'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, controller.text), child: const Text('Open')),
        ],
      ),
    );
    final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.isEmpty || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminPhoneLookupPage(phone: digits)));
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return DefaultTabController(
      length: widget.ownerId == null ? 3 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.ownerName == null ? 'Contacts' : "${widget.ownerName}'s contacts"),
          actions: [IconButton(tooltip: 'Look up a number', icon: const Icon(LucideIcons.search), onPressed: _lookup)],
          bottom: widget.ownerId != null
              ? null
              : const TabBar(
                  isScrollable: true,
                  tabs: [
                    Tab(text: 'All contacts'),
                    Tab(text: 'Same number'),
                    Tab(text: 'Recurring'),
                  ],
                ),
        ),
        body: Column(
          children: [
            if (s != null && widget.ownerId == null)
              SizedBox(
                height: 74,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  children: [
                    _Stat('Contacts', s.totalContacts),
                    _Stat('Unique numbers', s.uniqueNumbers),
                    _Stat('Saved by 2+', s.duplicateNumbers),
                    _Stat('Registered', s.registeredContacts),
                    _Stat('Users with contacts', s.owners),
                    _Stat('Active recurring', s.activeRecurring),
                  ],
                ),
              ),
            Expanded(
              child: widget.ownerId != null
                  ? _AllContactsTab(ownerId: widget.ownerId)
                  : const TabBarView(children: [_AllContactsTab(), _DuplicatesTab(), _AdminRecurringTab()]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: context.colors.textMuted)),
          Text('$value', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _AllContactsTab extends ConsumerStatefulWidget {
  const _AllContactsTab({this.ownerId});

  final String? ownerId;

  @override
  ConsumerState<_AllContactsTab> createState() => _AllContactsTabState();
}

class _AllContactsTabState extends ConsumerState<_AllContactsTab> with AutomaticKeepAliveClientMixin {
  final _table = AdminTableController();

  @override
  bool get wantKeepAlive => true;

  Future<void> _delete(Contact c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete "${c.name}"?'),
        content: Text('Removes it from ${c.ownerName ?? 'the owner'}\'s address book.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(contactsRepositoryProvider).adminDelete(c.id);
      _table.refresh();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final access = ref.watch(adminAccessProvider).value;
    final canDelete = access == null || access.can('contacts:delete');
    return AdminDataTable<Contact>(
      controller: _table,
      fetch: (q) => ref.read(adminListsRepositoryProvider).list('/admin/contacts', {...q, 'ownerId': ?widget.ownerId}, Contact.fromJson),
      searchHint: 'Contact or owner name / phone',
      initialSortBy: 'createdAt',
      quickFilters: const [
        AdminQuickFilter('All', {'duplicates': null, 'registered': null, 'hasOrders': null}),
        AdminQuickFilter('Saved by 2+', {'duplicates': 'true', 'registered': null, 'hasOrders': null}),
        AdminQuickFilter('Registered', {'registered': 'true', 'duplicates': null, 'hasOrders': null}),
        AdminQuickFilter('Never shipped', {'hasOrders': 'false', 'duplicates': null, 'registered': null}),
      ],
      filterFields: const [
        AdminFilterField.boolean('duplicates', 'Saved by', yes: '2+ users', no: '1 user'),
        AdminFilterField.boolean('registered', 'Registered'),
        AdminFilterField.boolean('hasOrders', 'Shipped', yes: 'Has shipments', no: 'Never shipped'),
        AdminFilterField.boolean('hasLocation', 'Has location'),
        AdminFilterField.boolean('favorite', 'Favourite'),
        AdminFilterField.choice('source', 'Source', [
          AdminFilterOption('MANUAL', 'Added by hand'),
          AdminFilterOption('DEVICE', 'Phone import'),
          AdminFilterOption('ORDER', 'Saved from order'),
        ]),
        AdminFilterField.text('tag', 'Tag'),
        AdminFilterField.text('phone', 'Phone'),
        AdminFilterField.dateRange('createdFrom', 'createdTo', 'Added'),
      ],
      onRowTap: (c) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminPhoneLookupPage(phone: c.phoneNumber))),
      rowActions: canDelete
          ? (context, c) => IconButton(icon: const Icon(LucideIcons.trash2, size: 18), onPressed: () => _delete(c))
          : null,
      compactTitle: (c) => c.displayName,
      compactSubtitle: (c) => [
        c.phoneNumber,
        if (c.ownerName != null) 'saved by ${c.ownerName} (${c.ownerPhone})',
        '${c.orderCount} shipped',
        c.source.toLowerCase(),
        if (c.isRegistered) 'registered',
      ].join(' · '),
      compactTrailing: (context, c) => const SizedBox.shrink(),
      columns: [
        AdminColumn('Name', text: (c) => c.displayName, sortKey: 'name'),
        AdminColumn('Phone', text: (c) => c.phoneNumber, sortKey: 'phoneNumber'),
        AdminColumn('Owner', text: (c) => c.ownerName == null ? '—' : '${c.ownerName} (${c.ownerPhone})', sortKey: 'ownerName'),
        AdminColumn('Shipped', text: (c) => '${c.orderCount}', sortKey: 'orderCount', numeric: true),
        AdminColumn('Last order', text: (c) => fmtDate(c.lastOrderedAt), sortKey: 'lastOrderedAt'),
        AdminColumn('Source', text: (c) => humanize(c.source)),
        AdminColumn('Registered', text: (c) => c.isRegistered ? 'Yes' : 'No'),
        AdminColumn('Added', text: (c) => fmtDate(c.createdAt), sortKey: 'createdAt'),
      ],
    );
  }
}

class _DuplicatesTab extends ConsumerStatefulWidget {
  const _DuplicatesTab();

  @override
  ConsumerState<_DuplicatesTab> createState() => _DuplicatesTabState();
}

class _DuplicatesTabState extends ConsumerState<_DuplicatesTab> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _nameMismatch = false;
  List<DuplicateGroup>? _groups;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final page = await ref
          .read(contactsRepositoryProvider)
          .adminDuplicates(search: _search.text.trim(), nameMismatch: _nameMismatch ? true : null);
      if (mounted) setState(() => _groups = page.data);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final groups = _groups;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'Number or saved name', prefixIcon: Icon(Icons.search)),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), _load);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _nameMismatch,
            onChanged: (v) {
              setState(() => _nameMismatch = v);
              _load();
            },
            title: const Text('Only numbers saved under different names'),
          ),
          if (groups == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (groups.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No number is saved by more than one user.')),
            ),
          for (final g in groups ?? const <DuplicateGroup>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                g.phoneNumber,
                style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${g.ownerCount} address books · ${g.orderCount} shipments · ${g.accountName != null ? 'account: ${g.accountName}' : 'no account'}\n${g.names.join(', ')}',
                style: TextStyle(color: context.colors.textMuted, fontSize: 12),
              ),
              isThreeLine: true,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminPhoneLookupPage(phone: g.phoneNumber))),
            ),
        ],
      ),
    );
  }
}

class _AdminRecurringTab extends ConsumerStatefulWidget {
  const _AdminRecurringTab();

  @override
  ConsumerState<_AdminRecurringTab> createState() => _AdminRecurringTabState();
}

class _AdminRecurringTabState extends ConsumerState<_AdminRecurringTab> with AutomaticKeepAliveClientMixin {
  bool? _active;
  bool _failing = false;
  List<RecurringOrder>? _items;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final page = await ref.read(contactsRepositoryProvider).adminRecurring(active: _active, failing: _failing ? true : null);
      if (mounted) setState(() => _items = page.data);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: _active == null,
                onSelected: (_) {
                  setState(() => _active = null);
                  _load();
                },
              ),
              ChoiceChip(
                label: const Text('Active'),
                selected: _active == true,
                onSelected: (_) {
                  setState(() => _active = true);
                  _load();
                },
              ),
              ChoiceChip(
                label: const Text('Paused'),
                selected: _active == false,
                onSelected: (_) {
                  setState(() => _active = false);
                  _load();
                },
              ),
              FilterChip(
                label: const Text('Last run failed'),
                selected: _failing,
                onSelected: (v) {
                  setState(() => _failing = v);
                  _load();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No recurring shipments.')),
            ),
          for (final r in items ?? const <RecurringOrder>[]) ...[
            RecurringOrderCard(recurring: r, onChanged: _load, admin: true),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// Everything about one number: the account, every address-book entry, orders.
class AdminPhoneLookupPage extends ConsumerWidget {
  const AdminPhoneLookupPage({super.key, required this.phone});

  final String phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(phone)),
      body: FutureBuilder<PhoneLookup>(
        future: ref.read(contactsRepositoryProvider).adminPhone(phone),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
          final d = snap.data!;
          final names = d.contacts.map((c) => c.name).toSet();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Saved by ${d.contacts.length} user(s)${names.length > 1 ? ' under ${names.length} names' : ''} · '
                'received ${d.asReceiver} · sent ${d.asSender}',
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.package, size: 18),
                label: const Text('Orders with this number'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FilteredOrdersPage(title: d.phoneNumber, phone: d.phoneNumber, admin: true),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Account', style: Theme.of(context).textTheme.titleMedium),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(d.accountName ?? 'No GoDelivery account uses this number'),
                subtitle: d.accountName == null
                    ? null
                    : Text('${d.accountRole} · ${d.accountRegistered ? 'registered' : 'receiver only (never signed in)'}'),
                trailing: d.accountId == null
                    ? null
                    : TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AdminContactsPage(ownerId: d.accountId, ownerName: d.accountName),
                          ),
                        ),
                        child: const Text('Their contacts'),
                      ),
              ),
              const SizedBox(height: 8),
              Text('Address book entries', style: Theme.of(context).textTheme.titleMedium),
              if (d.contacts.isEmpty) const Text('Nobody has saved this number.'),
              for (final c in d.contacts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.displayName),
                  subtitle: Text(
                    'Saved by ${c.ownerName} (${c.ownerPhone}) · ${c.source.toLowerCase()} · ${formatDateTime(c.createdAt)} · ${c.orderCount} shipped'
                    '${c.location != null ? '\n${c.location!.addressLine}' : ''}',
                    style: TextStyle(color: context.colors.textMuted, fontSize: 12),
                  ),
                  onTap: c.ownerId == null
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AdminContactsPage(ownerId: c.ownerId, ownerName: c.ownerName),
                          ),
                        ),
                ),
            ],
          );
        },
      ),
    );
  }
}
