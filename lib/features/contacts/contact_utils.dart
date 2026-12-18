import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as device;
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../models/contact.dart';
import '../../models/location.dart';
import '../../widgets/location_picker.dart';

/// "+977 980-0000000", "09800000000" → "9800000000"; null if not a Nepal mobile.
String? normalizeNepaliPhone(String? raw) {
  if (raw == null) return null;
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.length == 13 && d.startsWith('977')) d = d.substring(3);
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  return RegExp(r'^(96|97|98)\d{8}$').hasMatch(d) ? d : null;
}

final shortDate = DateFormat('d MMM y');
final runDate = DateFormat('EEE d MMM, HH:mm');

String errorText(Object e, [String fallback = 'Something went wrong.']) =>
    e is ApiException ? e.message : fallback;

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

PickedLocation? contactPicked(Contact c) {
  final l = c.location;
  if (l == null) return null;
  return PickedLocation(
    latitude: l.latitude,
    longitude: l.longitude,
    address: l.addressLine,
    placeNodeId: l.placeNodeId,
    landmark: l.landmark,
    landmarkId: l.landmarkId,
    name: l.label,
  );
}

LocationInput pickedToInput(PickedLocation p, [String fallback = 'Delivery location']) => LocationInput(
  addressLine: p.address ?? p.name ?? fallback,
  latitude: p.latitude,
  longitude: p.longitude,
  landmark: p.landmark,
  landmarkId: p.landmarkId,
  placeNodeId: p.placeNodeId,
);

/// One entry read from the phone's address book.
class DeviceEntry {
  const DeviceEntry(this.name, this.phone, this.email);
  final String name;
  final String phone;
  final String? email;
}

/// Asks for contact permission and reads every phone-book entry with a valid
/// Nepal mobile number (one entry per number). Null when permission is denied.
Future<List<DeviceEntry>?> readDeviceContacts(BuildContext context) async {
  final permission = await device.FlutterContacts.permissions.request(device.PermissionType.read);
  if (permission != device.PermissionStatus.granted) {
    if (context.mounted) showSnack(context, 'Allow contact access in Settings to use your phone contacts.');
    return null;
  }
  final all = await device.FlutterContacts.getAll(
    properties: {device.ContactProperty.name, device.ContactProperty.phone, device.ContactProperty.email},
  );
  final seen = <String>{};
  final out = <DeviceEntry>[];
  for (final c in all) {
    for (final p in c.phones) {
      final phone = normalizeNepaliPhone(p.number);
      if (phone == null || !seen.add(phone)) continue;
      final name = (c.displayName ?? '').trim();
      out.add(DeviceEntry(name.isEmpty ? phone : name, phone, c.emails.isEmpty ? null : c.emails.first.address));
    }
  }
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}

/// Phone-book picker. Single mode returns one entry; multi mode returns a list.
class DeviceContactsSheet extends StatefulWidget {
  const DeviceContactsSheet({super.key, required this.entries, this.multi = false, this.alreadySaved = const {}});

  final List<DeviceEntry> entries;
  final bool multi;
  final Set<String> alreadySaved;

  static Future<DeviceEntry?> pickOne(BuildContext context) async {
    final entries = await readDeviceContacts(context);
    if (entries == null || !context.mounted) return null;
    final result = await showModalBottomSheet<List<DeviceEntry>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DeviceContactsSheet(entries: entries),
    );
    return result == null || result.isEmpty ? null : result.first;
  }

  @override
  State<DeviceContactsSheet> createState() => _DeviceContactsSheetState();
}

class _DeviceContactsSheetState extends State<DeviceContactsSheet> {
  final _search = TextEditingController();
  final _selected = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final list = widget.entries
        .where((e) => q.isEmpty || e.name.toLowerCase().contains(q) || e.phone.contains(q.replaceAll(RegExp(r'\D'), '')))
        .toList();
    final selectable = list.where((e) => !widget.alreadySaved.contains(e.phone)).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                autofocus: !widget.multi,
                decoration: const InputDecoration(hintText: 'Search phone contacts', prefixIcon: Icon(Icons.search)),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (widget.multi)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Text('${_selected.length} selected'),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() {
                        if (selectable.every((e) => _selected.contains(e.phone))) {
                          _selected.removeAll(selectable.map((e) => e.phone));
                        } else {
                          _selected.addAll(selectable.map((e) => e.phone));
                        }
                      }),
                      child: const Text('Select all shown'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('No matching contacts with a Nepal mobile number.'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final e = list[i];
                        final saved = widget.alreadySaved.contains(e.phone);
                        if (widget.multi) {
                          return CheckboxListTile(
                            value: saved || _selected.contains(e.phone),
                            onChanged: saved
                                ? null
                                : (v) => setState(() => v == true ? _selected.add(e.phone) : _selected.remove(e.phone)),
                            title: Text(e.name),
                            subtitle: Text(saved ? '${e.phone} · already saved' : e.phone),
                          );
                        }
                        return ListTile(
                          leading: CircleAvatar(child: Text(e.name.characters.first.toUpperCase())),
                          title: Text(e.name),
                          subtitle: Text(e.phone),
                          onTap: () => Navigator.pop(context, [e]),
                        );
                      },
                    ),
            ),
            if (widget.multi)
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, widget.entries.where((e) => _selected.contains(e.phone)).toList()),
                  child: Text('Import ${_selected.length}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
