import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../models/landmark.dart';
import '../models/place.dart';
import 'landmark_field.dart';
import 'location_picker.dart';
import 'primary_button.dart';

/// Pick a location from the admin's list: one dropdown per level
/// (Zone → Area → …), the searchable landmark box, then an optional
/// fine-tune of the pin on a map (starts at the place's coordinates).
/// [places] loaded for a leg (`places.leg`) only hold what that leg offers;
/// the pick is then also checked with `POST /places/check`.
class PlaceListPickerPage extends StatefulWidget {
  const PlaceListPickerPage({
    super.key,
    required this.places,
    this.initial,
    this.askLandmark = true,
  });

  final PublicPlaces places;
  final PickedLocation? initial;
  final bool askLandmark;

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
  LandmarkValue _landmark = LandmarkValue.empty;
  String? _leafId;

  /// Place the picked listed landmark hangs off (unknown for a saved
  /// address opened again).
  String? _landmarkNodeId;

  /// Pin chosen on the map (fine-tune) or from a picked landmark; null means
  /// "use the place's own coordinates".
  ({double lat, double lng})? _pin;
  bool _pinFromUser = false;

  /// Why the leg can't use the current pick (server text), if so.
  String? _legWarning;
  int _legSeq = 0;
  bool _confirming = false;

  LocationLeg? get _leg => widget.places.leg;

  bool get _showLandmark => widget.askLandmark && widget.places.landmarkEnabled;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final initialId = initial?.placeNodeId;
    if (initialId != null && _byId.containsKey(initialId)) {
      _leafId = initialId;
      _pin = (lat: initial!.latitude, lng: initial.longitude);
      _pinFromUser = true;
    }
    _landmark = LandmarkValue(text: initial?.landmark ?? '', id: initial?.landmarkId);
    if (_leafId != null) WidgetsBinding.instance.addPostFrameCallback((_) => _refreshLegCheck());
  }

  /// Checks the current pick against the leg and shows why not.
  Future<void> _refreshLegCheck() async {
    final current = _current();
    if (_leg == null || current == null) {
      if (_legWarning != null) setState(() => _legWarning = null);
      return;
    }
    final seq = ++_legSeq;
    final reason = await locationLegRefusal(
      context,
      _leg,
      placeNodeId: current.placeNodeId,
      landmarkId: current.landmarkId,
      latitude: current.latitude,
      longitude: current.longitude,
    );
    if (!mounted || seq != _legSeq) return;
    setState(() => _legWarning = reason);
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

  /// True when [a] is [b] or one of its parents.
  bool _isAncestorOrSelf(String a, String b) => _path(b).any((n) => n.id == a);

  /// Whether a landmark on [nodeId] still fits the place [leafId]: on its
  /// path (a parent's landmark) or somewhere below it.
  bool _landmarkFits(String? nodeId, String? leafId) {
    if (nodeId == null || leafId == null) return true;
    return _isAncestorOrSelf(nodeId, leafId) || _isAncestorOrSelf(leafId, nodeId);
  }

  void _selectLevel(String? id) {
    setState(() {
      final before = _leafId;
      _leafId = id;
      // A different place: its own coordinates apply again.
      _pin = null;
      _pinFromUser = false;
      // A listed landmark that belongs elsewhere no longer applies.
      if (_landmark.id != null && id != before) {
        final keep = _landmarkNodeId != null && _landmarkFits(_landmarkNodeId, id);
        if (!keep) {
          _landmark = LandmarkValue.empty;
          _landmarkNodeId = null;
        }
      }
    });
    _refreshLegCheck();
  }

  void _onLandmarkPicked(Landmark l) {
    setState(() {
      _landmarkNodeId = l.placeNodeId;
      // Fill Zone → Area → … from the landmark's place, unless the current
      // pick is already deeper on the same branch.
      final node = l.placeNodeId;
      if (node != null && _byId.containsKey(node)) {
        final current = _leafId;
        final deeperAlready = current != null && _isAncestorOrSelf(node, current);
        if (!deeperAlready && current != node) {
          _leafId = node;
          if (!_pinFromUser) _pin = null;
        }
      }
      if (!_pinFromUser && l.latitude != null && l.longitude != null) {
        _pin = (lat: l.latitude!, lng: l.longitude!);
      }
    });
    _refreshLegCheck();
  }

  PickedLocation? _current() {
    if (_leafId == null) return null;
    final path = _path(_leafId);
    final leaf = path.last;
    final landmark = _landmark.text.trim();
    return PickedLocation(
      latitude: _pin?.lat ?? leaf.latitude,
      longitude: _pin?.lng ?? leaf.longitude,
      name: leaf.name,
      address: path.reversed.map((n) => n.name).join(', '),
      placeNodeId: leaf.id,
      landmark: _showLandmark && landmark.isNotEmpty ? landmark : null,
      landmarkId: _showLandmark && landmark.isNotEmpty ? _landmark.id : null,
    );
  }

  Future<void> _fineTune() async {
    final current = _current();
    if (current == null) return;
    final adjusted = await LocationPicker.adjustPin(context, current, leg: _leg);
    if (adjusted == null || !mounted) return;
    setState(() {
      _pin = (lat: adjusted.latitude, lng: adjusted.longitude);
      _pinFromUser = true;
    });
    _refreshLegCheck();
  }

  Future<void> _confirm() async {
    if (_confirming) return;
    final missing = _missingLevel;
    if (missing != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Select a ${missing.toLowerCase()}.')));
      return;
    }
    if (_showLandmark && widget.places.landmarkRequired && _landmark.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter the nearest landmark.')));
      return;
    }
    final current = _current();
    if (_leg != null && current != null) {
      setState(() => _confirming = true);
      final reason = await locationLegRefusal(
        context,
        _leg,
        placeNodeId: current.placeNodeId,
        landmarkId: current.landmarkId,
        latitude: current.latitude,
        longitude: current.longitude,
      );
      if (!mounted) return;
      setState(() {
        _confirming = false;
        _legWarning = reason;
      });
      if (reason != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
        return;
      }
    }
    Navigator.of(context).pop(current);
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
            // Selected id in the key: a landmark pick refills the levels.
            key: ValueKey('level-$depth-$parent-$selected'),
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
            onChanged: _selectLevel,
          ),
        ),
      );
      if (selected == null) break;
      parent = selected;
    }
    final current = _current();

    return Scaffold(
      appBar: AppBar(title: const Text('Choose location')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (widget.places.nodes.isEmpty)
              Text('No places have been set up yet.', style: TextStyle(color: context.colors.textMuted)),
            ...dropdowns,
            if (_showLandmark) ...[
              LandmarkField(
                // Search follows the deepest selected level.
                leg: _leg,
                nodeId: _leafId,
                value: _landmark,
                isRequired: widget.places.landmarkRequired,
                onChanged: (v) {
                  final hadId = _landmark.id != null;
                  setState(() => _landmark = v);
                  // A listed landmark dropped: its refusal may no longer apply.
                  if (hadId && v.id == null && _legWarning != null) _refreshLegCheck();
                },
                onPicked: _onLandmarkPicked,
              ),
              const SizedBox(height: 14),
            ],
            if (path.isNotEmpty)
              Text(
                path.map((n) => n.name).join(' › '),
                style: TextStyle(color: context.colors.textMuted, fontSize: 13),
              ),
            if (current != null) ...[
              const SizedBox(height: 14),
              LocationPreview(
                key: ValueKey('${current.latitude},${current.longitude}'),
                location: current,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _fineTune,
                icon: const Icon(LucideIcons.crosshair, size: 16),
                label: Text(_pinFromUser ? 'Pin adjusted · adjust again' : 'Fine-tune pin on map'),
              ),
            ],
            if (_legWarning != null) ...[
              const SizedBox(height: 12),
              Text(_legWarning!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Use this location',
              enabled: _leafId != null && !_confirming && _legWarning == null,
              onPressed: _confirm,
            ),
          ],
        ),
      ),
    );
  }
}
