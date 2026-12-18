import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../data/contacts_repository.dart';
import '../../data/order_repository.dart';
import '../../models/contact.dart';
import '../orders/create_order_sheet.dart';
import 'contact_detail_page.dart';
import 'contact_form_page.dart';
import 'contact_utils.dart';
import 'filtered_orders_page.dart';
import '../../core/utils/date_format.dart';

/// Opens the new-shipment sheet with the receiver prefilled.
Future<void> sendToContact(BuildContext context, Contact contact) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => CreateOrderSheet(initialContact: contact),
  );
}

/// Saved contacts, plus everyone the user shipped to / received from.
class ContactsPage extends ConsumerStatefulWidget {
  const ContactsPage({super.key});

  @override
  ConsumerState<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends ConsumerState<ContactsPage> {
  final _savedKey = GlobalKey<_SavedContactsTabState>();

  Future<void> _importFromPhone() async {
    final entries = await readDeviceContacts(context);
    if (entries == null || !mounted) return;
    Set<String> saved = {};
    try {
      final existing = await ref.read(contactsRepositoryProvider).list(pageSize: 100);
      saved = existing.data.map((c) => c.phoneNumber).toSet();
    } catch (_) {}
    if (!mounted) return;
    final picked = await showModalBottomSheet<List<DeviceEntry>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DeviceContactsSheet(entries: entries, multi: true, alreadySaved: saved),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    try {
      final result = await ref.read(contactsRepositoryProvider).import([
        for (final e in picked) {'name': e.name, 'phoneNumber': e.phone, if (e.email != null) 'email': e.email!},
      ]);
      if (!mounted) return;
      showSnack(context, 'Imported ${result.created} · already saved ${result.skipped}');
      _savedKey.currentState?.reload();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e, 'Import failed.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Contacts'),
          actions: [
            IconButton(tooltip: 'Import from phone', icon: const Icon(LucideIcons.download), onPressed: _importFromPhone),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [Tab(text: 'Saved'), Tab(text: 'Sent to'), Tab(text: 'Received from')],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'New contact',
          onPressed: () async {
            final saved = await Navigator.of(context).push<Contact>(
              MaterialPageRoute(builder: (_) => const ContactFormPage()),
            );
            if (saved != null) _savedKey.currentState?.reload();
          },
          child: const Icon(LucideIcons.userPlus),
        ),
        body: TabBarView(
          children: [
            _SavedContactsTab(key: _savedKey),
            const _PeopleTab(direction: 'sent'),
            const _PeopleTab(direction: 'received'),
          ],
        ),
      ),
    );
  }
}

class _SavedContactsTab extends ConsumerStatefulWidget {
  const _SavedContactsTab({super.key});

  @override
  ConsumerState<_SavedContactsTab> createState() => _SavedContactsTabState();
}

class _SavedContactsTabState extends ConsumerState<_SavedContactsTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String? _tag;
  String _sort = 'name';
  bool _favorites = false;
  List<ContactTag> _tags = const [];
  List<Contact>? _contacts;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    final repo = ref.read(contactsRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.list(search: _search.text.trim(), tag: _tag, sort: _sort, favorite: _favorites ? true : null, pageSize: 100),
        repo.tags(),
      ]);
      if (!mounted) return;
      setState(() {
        _contacts = (results[0] as dynamic).data as List<Contact>;
        _tags = results[1] as List<ContactTag>;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final contacts = _contacts;
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'Search name, nickname, number', prefixIcon: Icon(Icons.search)),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), reload);
            },
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  avatar: const Icon(LucideIcons.star, size: 14),
                  label: const Text('Favourites'),
                  selected: _favorites,
                  onSelected: (v) {
                    setState(() => _favorites = v);
                    reload();
                  },
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  initialValue: _sort,
                  onSelected: (v) {
                    setState(() => _sort = v);
                    reload();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'name', child: Text('Favourites, then A–Z')),
                    PopupMenuItem(value: 'last_ordered', child: Text('Last sent to')),
                    PopupMenuItem(value: 'frequent', child: Text('Most sent to')),
                    PopupMenuItem(value: 'recent', child: Text('Recently added')),
                  ],
                  child: const Chip(avatar: Icon(LucideIcons.arrowUpDown, size: 14), label: Text('Sort')),
                ),
                for (final t in _tags) ...[
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('${t.tag} · ${t.count}'),
                    selected: _tag == t.tag,
                    onSelected: (v) {
                      setState(() => _tag = v ? t.tag : null);
                      reload();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (contacts == null && _error == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(_error!)))
          else if (contacts!.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No contacts yet. Add people you send to often, import them from your phone, or turn on "Save to contacts" when you send.',
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final c in contacts) _ContactTile(contact: c, onChanged: reload),
        ],
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.contact, required this.onChanged});

  final Contact contact;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = contact;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(child: Text(c.name.characters.first.toUpperCase())),
      title: Row(
        children: [
          Flexible(child: Text(c.displayName, overflow: TextOverflow.ellipsis)),
          if (c.isFavorite)
            const Padding(padding: EdgeInsets.only(left: 4), child: Icon(LucideIcons.star, size: 14, color: Colors.amber)),
        ],
      ),
      subtitle: Text(
        [
          c.phoneNumber,
          if (c.tags.isNotEmpty) c.tags.join(', '),
          if (c.orderCount > 0) '${c.orderCount} sent',
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.colors.textMuted),
      ),
      trailing: IconButton(
        tooltip: 'Send shipment',
        icon: const Icon(LucideIcons.send),
        onPressed: () => sendToContact(context, c),
      ),
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ContactDetailPage(contactId: c.id)));
        onChanged();
      },
    );
  }
}

class _PeopleTab extends ConsumerStatefulWidget {
  const _PeopleTab({required this.direction});

  final String direction;

  @override
  ConsumerState<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends ConsumerState<_PeopleTab> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Person>? _people;
  String? _error;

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
      final page = await ref.read(contactsRepositoryProvider).people(direction: widget.direction, search: _search.text.trim());
      if (mounted) setState(() => _people = page.data);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final people = _people;
    final sent = widget.direction == 'sent';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'Search name or number', prefixIcon: Icon(Icons.search)),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), _load);
            },
          ),
          const SizedBox(height: 8),
          if (people == null && _error == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(_error!)))
          else if (people!.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(sent ? 'People you ship to appear here.' : 'People who ship to you appear here.', textAlign: TextAlign.center),
            )
          else
            for (final p in people)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                subtitle: Text(
                  '${p.phoneNumber} · ${p.orderCount} order${p.orderCount == 1 ? '' : 's'} · last ${formatDateTime(p.lastOrderAt)}',
                  style: TextStyle(color: context.colors.textMuted),
                ),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => FilteredOrdersPage(
                    title: p.name,
                    role: sent ? OrderRoleFilter.sent : OrderRoleFilter.received,
                    receiverPhone: sent ? p.phoneNumber : null,
                    senderPhone: sent ? null : p.phoneNumber,
                  ),
                )),
                trailing: p.contactId != null
                    ? const Icon(LucideIcons.bookmarkCheck, color: AppColors.primary)
                    : IconButton(
                        tooltip: 'Save to contacts',
                        icon: const Icon(LucideIcons.userPlus),
                        onPressed: () async {
                          final saved = await Navigator.of(context).push<Contact>(MaterialPageRoute(
                            builder: (_) => ContactFormPage(initialName: p.name, initialPhone: p.phoneNumber),
                          ));
                          if (saved != null) _load();
                        },
                      ),
              ),
        ],
      ),
    );
  }
}
