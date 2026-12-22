import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/places_repository.dart';
import '../../../data/rider_self_repository.dart';
import '../../../models/landmark.dart';
import '../../../models/place.dart';
import '../../../widgets/location_picker.dart';
import '../../../widgets/place_list_picker_page.dart';

/// Rider suggests a landmark (`POST /places/landmarks/rider`); admins review
/// it. The pin defaults to the rider's current GPS position.
class AddLandmarkPage extends ConsumerStatefulWidget {
  const AddLandmarkPage({super.key});

  @override
  ConsumerState<AddLandmarkPage> createState() => _AddLandmarkPageState();
}

class _AddLandmarkPageState extends ConsumerState<AddLandmarkPage> {
  final _name = TextEditingController();
  final _notes = TextEditingController();
  final _customType = TextEditingController();
  String? _type;
  PickedLocation? _pin;
  PickedLocation? _place;
  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _useGps();
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _customType.dispose();
    super.dispose();
  }

  Future<void> _useGps() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() => _pin = PickedLocation(latitude: p.latitude, longitude: p.longitude, address: 'My current location'));
    } catch (_) {
      // Rider can still place the pin by hand.
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _movePin() async {
    final start = _pin ??
        (_place == null ? null : PickedLocation(latitude: _place!.latitude, longitude: _place!.longitude, address: _place!.address));
    final picked = start == null
        ? await LocationPicker.pickLocation(context, askLandmark: false)
        : await LocationPicker.adjustPin(context, start);
    if (picked != null && mounted) setState(() => _pin = picked);
  }

  Future<void> _pickPlace() async {
    PublicPlaces places;
    try {
      places = await ref.read(publicPlacesProvider(null).future);
    } catch (_) {
      places = PublicPlaces.fallback;
    }
    if (!mounted) return;
    if (places.nodes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No place list has been set up.')),
      );
      return;
    }
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => PlaceListPickerPage(places: places, askLandmark: false),
      ),
    );
    if (picked != null && mounted) setState(() => _place = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final pin = _pin;
    if (name.isEmpty || pin == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a name and set the pin.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(riderSelfRepositoryProvider).suggestLandmark(
        name: name,
        type: _type,
        customType: _type == 'OTHER' ? _customType.text : null,
        latitude: pin.latitude,
        longitude: pin.longitude,
        placeNodeId: _place?.placeNodeId,
        notes: _notes.text,
      );
      ref.invalidate(myLandmarkSuggestionsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Landmark sent for review.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Could not save the landmark.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = ref.watch(landmarkTypesProvider).valueOrNull ?? const <LandmarkType>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Add landmark')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Pashupati Gate, Shanti Chowk',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text('Type', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (types.isEmpty)
            Text('Loading types…', style: TextStyle(color: context.colors.textMuted))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in types)
                  ChoiceChip(
                    label: Text('${t.icon} ${t.label}'),
                    selected: _type == t.type,
                    onSelected: (v) => setState(() => _type = v ? t.type : null),
                  ),
              ],
            ),
          if (_type == 'OTHER') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _customType,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What is it?',
                hintText: 'e.g. Water tank, Statue',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('Pin', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_pin != null) ...[
            LocationPreview(key: ValueKey('${_pin!.latitude},${_pin!.longitude}'), location: _pin!),
            const SizedBox(height: 6),
            Text(
              '${_pin!.latitude.toStringAsFixed(6)}, ${_pin!.longitude.toStringAsFixed(6)}',
              style: TextStyle(fontSize: 12, color: context.colors.textMuted),
            ),
          ] else
            Text(
              _locating ? 'Getting your location…' : 'No pin yet.',
              style: TextStyle(color: context.colors.textMuted),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _locating ? null : _useGps,
                icon: const Icon(LucideIcons.locateFixed, size: 16),
                label: const Text('Use my GPS'),
              ),
              OutlinedButton.icon(
                onPressed: _movePin,
                icon: const Icon(LucideIcons.crosshair, size: 16),
                label: Text(_pin == null ? 'Place on map' : 'Move pin'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Place (optional)', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.listTree),
            title: Text(_place?.address ?? 'Choose the area from the list'),
            trailing: _place == null
                ? const Icon(LucideIcons.chevronRight, size: 18)
                : IconButton(
                    onPressed: () => setState(() => _place = null),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
            onTap: _pickPlace,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Notes for the admin (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Sending…' : 'Send for review'),
          ),
        ],
      ),
    );
  }
}
