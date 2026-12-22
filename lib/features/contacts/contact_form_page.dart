import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/contacts_repository.dart';
import '../../models/contact.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/location_picker.dart';
import '../../widgets/primary_button.dart';
import 'contact_utils.dart';
import '../../models/place.dart';

/// Add or edit a saved contact. Pops with the saved [Contact].
class ContactFormPage extends ConsumerStatefulWidget {
  const ContactFormPage({super.key, this.contact, this.initialName, this.initialPhone});

  final Contact? contact;
  final String? initialName;
  final String? initialPhone;

  @override
  ConsumerState<ContactFormPage> createState() => _ContactFormPageState();
}

class _ContactFormPageState extends ConsumerState<ContactFormPage> {
  late final _name = TextEditingController(text: widget.contact?.name ?? widget.initialName ?? '');
  late final _nickname = TextEditingController(text: widget.contact?.nickname ?? '');
  late final _phone = TextEditingController(text: widget.contact?.phoneNumber ?? widget.initialPhone ?? '');
  late final _altPhone = TextEditingController(text: widget.contact?.alternatePhone ?? '');
  late final _email = TextEditingController(text: widget.contact?.email ?? '');
  late final _tags = TextEditingController(text: widget.contact?.tags.join(', ') ?? '');
  late final _notes = TextEditingController(text: widget.contact?.notes ?? '');
  late bool _favorite = widget.contact?.isFavorite ?? false;
  late PickedLocation? _location = widget.contact == null ? null : contactPicked(widget.contact!);
  bool _fromDevice = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _nickname, _phone, _altPhone, _email, _tags, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickFromPhone() async {
    final entry = await DeviceContactsSheet.pickOne(context);
    if (entry == null) return;
    setState(() {
      _phone.text = entry.phone;
      if (_name.text.trim().isEmpty) _name.text = entry.name;
      if (_email.text.trim().isEmpty && entry.email != null) _email.text = entry.email!;
      _fromDevice = true;
    });
  }

  Future<void> _pickLocation() async {
    final picked = await LocationPicker.pickLocation(
      context,
      initialLocation: _location,
      leg: LocationLeg.delivery,
    );
    if (picked != null) setState(() => _location = picked);
  }

  Future<void> _save() async {
    final phone = normalizeNepaliPhone(_phone.text);
    if (_name.text.trim().isEmpty || phone == null) {
      showSnack(context, 'Enter a name and a valid 10-digit mobile number.');
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(contactsRepositoryProvider);
    final tags = _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    try {
      final existing = widget.contact;
      final saved = existing == null
          ? await repo.create(
              name: _name.text.trim(),
              phoneNumber: phone,
              nickname: _nickname.text.trim(),
              alternatePhone: _altPhone.text.trim(),
              email: _email.text.trim(),
              tags: tags,
              notes: _notes.text.trim(),
              isFavorite: _favorite,
              location: _location == null ? null : pickedToInput(_location!),
              source: _fromDevice ? 'DEVICE' : null,
            )
          : await repo.update(
              existing.id,
              name: _name.text.trim(),
              phoneNumber: phone,
              nickname: _nickname.text.trim(),
              alternatePhone: _altPhone.text.trim(),
              email: _email.text.trim(),
              tags: tags,
              notes: _notes.text.trim(),
              isFavorite: _favorite,
              location: _location == null ? null : pickedToInput(_location!),
              clearLocation: _location == null && existing.location != null,
            );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e, 'Could not save the contact.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)];
    return Scaffold(
      appBar: AppBar(title: Text(widget.contact == null ? 'New contact' : 'Edit contact')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          AppTextField(
            controller: _phone,
            label: 'Phone number',
            hint: '98XXXXXXXX',
            keyboardType: TextInputType.phone,
            inputFormatters: digits,
            suffix: IconButton(
              tooltip: 'Pick from phone contacts',
              icon: const Icon(Icons.contacts),
              onPressed: _pickFromPhone,
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(controller: _name, label: 'Name', textCapitalization: TextCapitalization.words),
          const SizedBox(height: 12),
          AppTextField(
            controller: _nickname,
            label: 'Nickname (optional)',
            hint: 'e.g. Mom, Wholesale - Ram',
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _altPhone,
            label: 'Other phone (optional)',
            keyboardType: TextInputType.phone,
            inputFormatters: digits,
          ),
          const SizedBox(height: 12),
          AppTextField(controller: _email, label: 'Email (optional)', keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 12),
          AppTextField(controller: _tags, label: 'Lists (comma separated)', hint: 'Family, Wholesale'),
          const SizedBox(height: 12),
          AppTextField(controller: _notes, label: 'Notes (optional)', maxLines: 3),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _favorite,
            onChanged: (v) => setState(() => _favorite = v),
            title: const Text('Favourite'),
            subtitle: const Text('Shown first in your contacts'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.mapPin),
            title: Text(_location == null ? 'Add usual delivery address' : (_location!.address ?? _location!.name ?? 'Address')),
            subtitle: _location == null ? const Text('Optional — saves typing when you send') : const Text('Tap to change'),
            trailing: _location == null
                ? const Icon(LucideIcons.chevronRight)
                : IconButton(
                    tooltip: 'Remove address',
                    icon: const Icon(LucideIcons.x),
                    onPressed: () => setState(() => _location = null),
                  ),
            onTap: _pickLocation,
          ),
          const SizedBox(height: 20),
          PrimaryButton(label: 'Save contact', loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
