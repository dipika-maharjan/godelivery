import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/place.dart';
import 'app_text_field.dart';
import 'location_picker.dart';
import 'primary_button.dart';

/// Pick a location from the admin's list: one dropdown per level
/// (Zone → Area → …) plus the optional landmark box.
class PlaceListPickerPage extends StatefulWidget {
  const PlaceListPickerPage({super.key, required this.places, this.initial});

  final PublicPlaces places;
  final PickedLocation? initial;

  @override
  State<PlaceListPickerPage> createState() => _PlaceListPickerPageState();
}

class _PlaceListPickerPageState extends State<PlaceListPickerPage> {
  late final Map<String, PublicPlace> _byId = {for (final n in widget.places.nodes) n.id: n};
  late final Map<String?, List<PublicPlace>> _children = () {
    final map = <String?, List<PublicPlace>>{};
    for (final n in widget.places.nodes) {
      (map[n.parentId] ??= []).add(n);
    }
    return map;
  }();
  final _landmark = TextEditingController();
  String? _leafId;

  @override
  void initState() {
    super.initState();
    final initialId = widget.initial?.placeNodeId;
    if (initialId != null && _byId.containsKey(initialId)) _leafId = initialId;
    _landmark.text = widget.initial?.landmark ?? '';
  }

  @override
  void dispose() {
    _landmark.dispose();
    super.dispose();
  }

  List<PublicPlace> _path(String? id) {
    final out = <PublicPlace>[];
    var cur = id == null ? null : _byId[id];
    while (cur != null) {
      out.insert(0, cur);
      cur = cur.parentId == null ? null : _byId[cur.parentId];
    }
    return out;
  }

  String? get _missingLevel {
    final path = _path(_leafId);
    final depth = path.length;
    final hasMore = (_children[_leafId] ?? const []).isNotEmpty;
    if (_leafId == null) return placeLevelName(widget.places.levels, 0);
    if (!hasMore) return null;
    for (final l in widget.places.levels) {
      if (l.depth == depth && l.isRequired) return l.name;
    }
    return null;
  }

  void _confirm() {
    final missing = _missingLevel;
    if (missing != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Select a ${missing.toLowerCase()}.')));
      return;
    }
    final landmark = _landmark.text.trim();
    if (widget.places.landmarkEnabled && widget.places.landmarkRequired && landmark.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter the nearest landmark.')));
      return;
    }
    final path = _path(_leafId);
    final leaf = path.last;
    Navigator.of(context).pop(
      PickedLocation(
        latitude: leaf.latitude,
        longitude: leaf.longitude,
        name: leaf.name,
        address: path.reversed.map((n) => n.name).join(', '),
        placeNodeId: leaf.id,
        landmark: widget.places.landmarkEnabled && landmark.isNotEmpty ? landmark : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = _path(_leafId);
    final dropdowns = <Widget>[];
    String? parent;
    for (var depth = 0;; depth++) {
      final options = _children[parent] ?? const <PublicPlace>[];
      if (options.isEmpty) break;
      final selected = depth < path.length ? path[depth].id : null;
      final name = placeLevelName(widget.places.levels, depth);
      dropdowns.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: DropdownButtonFormField<String>(
            key: ValueKey('level-$depth-$parent'),
            initialValue: selected,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: name,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            hint: Text('Select ${name.toLowerCase()}'),
            items: [
              for (final o in options) DropdownMenuItem(value: o.id, child: Text(o.name)),
            ],
            onChanged: (id) => setState(() => _leafId = id),
          ),
        ),
      );
      if (selected == null) break;
      parent = selected;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Choose location')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (widget.places.nodes.isEmpty)
              Text('No places have been set up yet.', style: TextStyle(color: context.colors.textMuted)),
            ...dropdowns,
            if (widget.places.landmarkEnabled) ...[
              AppTextField(
                controller: _landmark,
                label: widget.places.landmarkRequired ? 'Nearest landmark' : 'Nearest landmark (optional)',
                hint: 'e.g. Near City Hospital',
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 14),
            ],
            if (path.isNotEmpty)
              Text(
                path.map((n) => n.name).join(' › '),
                style: TextStyle(color: context.colors.textMuted, fontSize: 13),
              ),
            const SizedBox(height: 20),
            PrimaryButton(label: 'Use this location', enabled: _leafId != null, onPressed: _confirm),
          ],
        ),
      ),
    );
  }
}
