import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/contacts_repository.dart';
import '../../models/contact.dart';

/// Bottom sheet listing saved contacts (recently used first) with search and
/// list chips. Returns the picked contact.
Future<Contact?> pickSavedContact(BuildContext context) {
  return showModalBottomSheet<Contact>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _SavedContactPicker(),
  );
}

class _SavedContactPicker extends ConsumerStatefulWidget {
  const _SavedContactPicker();

  @override
  ConsumerState<_SavedContactPicker> createState() => _SavedContactPickerState();
}

class _SavedContactPickerState extends ConsumerState<_SavedContactPicker> {
  final _search = TextEditingController();
  Timer? _debounce;
  String? _tag;
  List<ContactTag> _tags = const [];
  List<Contact>? _contacts;

  @override
  void initState() {
    super.initState();
    _load();
    ref.read(contactsRepositoryProvider).tags().then((t) {
      if (mounted) setState(() => _tags = t);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final q = _search.text.trim();
      final page = await ref.read(contactsRepositoryProvider).list(
        search: q,
        tag: _tag,
        sort: q.isEmpty ? 'last_ordered' : 'name',
      );
      if (mounted) setState(() => _contacts = page.data);
    } catch (_) {
      if (mounted) setState(() => _contacts = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contacts = _contacts;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search saved contacts', prefixIcon: Icon(Icons.search)),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300), _load);
                },
              ),
            ),
            if (_tags.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final t in _tags)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FilterChip(
                          label: Text('${t.tag} · ${t.count}'),
                          selected: _tag == t.tag,
                          onSelected: (v) {
                            setState(() => _tag = v ? t.tag : null);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: contacts == null
                  ? const Center(child: CircularProgressIndicator())
                  : contacts.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'No saved contacts yet. Turn on "Save to contacts" when you send a shipment.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: contacts.length,
                      itemBuilder: (context, i) {
                        final c = contacts[i];
                        return ListTile(
                          leading: CircleAvatar(child: Text(c.name.characters.first.toUpperCase())),
                          title: Row(
                            children: [
                              Flexible(child: Text(c.displayName, overflow: TextOverflow.ellipsis)),
                              if (c.isFavorite) const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(LucideIcons.star, size: 14, color: Colors.amber),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            '${c.phoneNumber}${c.location != null ? ' · ${c.location!.addressLine}' : ' · no address'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: c.orderCount > 0 ? Text('${c.orderCount} sent') : null,
                          onTap: () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
