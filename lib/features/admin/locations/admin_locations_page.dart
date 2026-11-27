import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/admin_access_repository.dart';
import '../../../data/places_repository.dart';
import '../../../models/admin_access.dart';
import '../../../models/place.dart';
import '../widgets/admin_gate.dart';

final _placesAdminProvider = FutureProvider.autoDispose<PlacesAdmin>((ref) {
  return ref.watch(placesRepositoryProvider).overview();
});

final _routesProvider = FutureProvider.autoDispose<List<PlaceRoute>>((ref) {
  return ref.watch(placesRepositoryProvider).routes();
});

String _err(Object e) => e is ApiException ? e.message : 'Something went wrong.';

/// Admin: the "pick from list" locations — list editor, route rates, settings.
class AdminLocationsPage extends ConsumerWidget {
  const AdminLocationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(adminAccessProvider).value ?? AdminAccess.none;
    final canPlaces = access.can('places:read');
    final canSettings = access.can('location_settings:read');
    if (!canPlaces && !canSettings) {
      return Scaffold(appBar: AppBar(title: const Text('Location lists')), body: const NoAccessView(what: 'location lists'));
    }
    final overview = ref.watch(_placesAdminProvider);
    return DefaultTabController(
      length: canPlaces ? 3 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Location lists'),
          bottom: TabBar(
            tabs: [
              if (canPlaces) const Tab(text: 'List'),
              if (canPlaces) const Tab(text: 'Route rates'),
              const Tab(text: 'Settings'),
            ],
          ),
        ),
        body: overview.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(_err(e))),
          data: (data) => TabBarView(
            children: [
              if (canPlaces) _ListTab(data: data, access: access),
              if (canPlaces) _RoutesTab(data: data, canEdit: access.can('places:update')),
              _SettingsTab(data: data, access: access),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- list tab

class _ListTab extends ConsumerStatefulWidget {
  const _ListTab({required this.data, required this.access});

  final PlacesAdmin data;
  final AdminAccess access;

  @override
  ConsumerState<_ListTab> createState() => _ListTabState();
}

class _ListTabState extends ConsumerState<_ListTab> {
  final List<PlaceNode> _trail = [];
  final Set<String> _selected = {};

  String? get _parentId => _trail.isEmpty ? null : _trail.last.id;
  int get _depth => _trail.length;

  List<PlaceNode> get _items {
    final list = widget.data.nodes.where((n) => n.parentId == _parentId).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder) != 0 ? a.sortOrder.compareTo(b.sortOrder) : a.name.compareTo(b.name));
    return list;
  }

  int _childCount(String id) => widget.data.nodes.where((n) => n.parentId == id).length;

  /// Rate a place would use: its own, else the nearest parent's.
  double? _effectiveRate(PlaceNode n) {
    PlaceNode? cur = n;
    while (cur != null) {
      if (cur.price != null) return cur.price;
      final pid = cur.parentId;
      cur = pid == null ? null : widget.data.nodes.where((x) => x.id == pid).firstOrNull;
    }
    return null;
  }

  Future<void> _run(Future<void> Function() body) async {
    try {
      await body();
      ref.invalidate(_placesAdminProvider);
      ref.invalidate(publicPlacesProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
    }
  }

  Future<void> _edit({PlaceNode? node}) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlaceForm(node: node, levelName: placeLevelName(widget.data.levels, node?.depth ?? _depth)),
    );
    if (result == null) return;
    await _run(() async {
      final repo = ref.read(placesRepositoryProvider);
      if (node == null) {
        final created = await repo.create(parentId: _parentId, name: result['name'] as String);
        final rest = Map<String, dynamic>.from(result)..remove('name');
        if (rest.isNotEmpty) await repo.patch([{'id': created.id, ...rest}]);
      } else {
        await repo.patch([{'id': node.id, ...result}]);
      }
    });
  }

  Future<void> _bulk() async {
    final controller = TextEditingController();
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${_selected.length} selected'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Rate (Rs) — blank inherits'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'off'), child: const Text('Deactivate')),
          TextButton(onPressed: () => Navigator.pop(context, 'on'), child: const Text('Activate')),
          TextButton(onPressed: () => Navigator.pop(context, 'rate'), child: const Text('Set rate')),
        ],
      ),
    );
    if (action == null) return;
    final rate = double.tryParse(controller.text.trim());
    await _run(() => ref.read(placesRepositoryProvider).patch([
          for (final id in _selected)
            {
              'id': id,
              if (action == 'rate') 'price': rate,
              if (action == 'on') 'isActive': true,
              if (action == 'off') 'isActive': false,
            },
        ]));
    setState(_selected.clear);
  }

  Future<void> _delete(List<String> ids) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete?'),
        content: Text('Delete ${ids.length} place(s) and everything inside them? Their route rates go too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => ref.read(placesRepositoryProvider).delete(ids));
    setState(_selected.clear);
  }

  Future<void> _move(PlaceNode node, int dir) async {
    final items = _items;
    final i = items.indexWhere((n) => n.id == node.id);
    final j = i + dir;
    if (j < 0 || j >= items.length) return;
    final reordered = [...items]..removeAt(i)..insert(j, node);
    await _run(() => ref.read(placesRepositoryProvider).patch([
          for (var k = 0; k < reordered.length; k++) {'id': reordered[k].id, 'sortOrder': k},
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.access;
    final items = _items;
    final levelName = placeLevelName(widget.data.levels, _depth);
    return Scaffold(
      floatingActionButton: a.can('places:create')
          ? FloatingActionButton.extended(
              heroTag: 'add-place',
              onPressed: () => _edit(),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              icon: const Icon(LucideIcons.plus),
              label: Text('Add $levelName'),
            )
          : null,
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                ActionChip(label: const Text('All'), onPressed: () => setState(() => _trail.clear())),
                for (var i = 0; i < _trail.length; i++) ...[
                  const Icon(LucideIcons.chevronRight, size: 14),
                  ActionChip(
                    label: Text(_trail[i].name),
                    onPressed: () => setState(() => _trail.removeRange(i + 1, _trail.length)),
                  ),
                ],
              ],
            ),
          ),
          if (_selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text('${_selected.length} selected'),
                  const Spacer(),
                  if (a.can('places:update')) TextButton(onPressed: _bulk, child: const Text('Set rate / active')),
                  if (a.can('places:delete'))
                    IconButton(onPressed: () => _delete(_selected.toList()), icon: const Icon(LucideIcons.trash2, color: AppColors.danger)),
                  IconButton(onPressed: () => setState(_selected.clear), icon: const Icon(LucideIcons.x)),
                ],
              ),
            ),
          Expanded(
            child: items.isEmpty
                ? Center(child: Text('No ${levelName.toLowerCase()} here yet.', style: TextStyle(color: context.colors.textMuted)))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final n = items[i];
                      final kids = _childCount(n.id);
                      final rate = _effectiveRate(n);
                      final selected = _selected.contains(n.id);
                      return Material(
                        color: selected ? AppColors.primary.withValues(alpha: 0.15) : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _selected.isNotEmpty
                              ? () => setState(() => selected ? _selected.remove(n.id) : _selected.add(n.id))
                              : () => setState(() => _trail.add(n)),
                          onLongPress: () => setState(() => selected ? _selected.remove(n.id) : _selected.add(n.id)),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                            decoration: BoxDecoration(
                              border: Border.all(color: context.colors.border),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        n.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          decoration: n.isActive ? null : TextDecoration.lineThrough,
                                        ),
                                      ),
                                      Text(
                                        [
                                          rate == null ? 'No rate' : 'Rs ${rate.toStringAsFixed(0)}${n.price == null ? ' (inherited)' : ''}',
                                          if (kids > 0) '$kids ${placeLevelName(widget.data.levels, n.depth + 1).toLowerCase()}(s)',
                                          if (n.code != null) n.code!,
                                        ].join(' · '),
                                        style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (v) {
                                    switch (v) {
                                      case 'edit':
                                        _edit(node: n);
                                      case 'up':
                                        _move(n, -1);
                                      case 'down':
                                        _move(n, 1);
                                      case 'delete':
                                        _delete([n.id]);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    if (a.can('places:update')) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                    if (a.can('places:update')) const PopupMenuItem(value: 'up', child: Text('Move up')),
                                    if (a.can('places:update')) const PopupMenuItem(value: 'down', child: Text('Move down')),
                                    if (a.can('places:delete')) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlaceForm extends StatefulWidget {
  const _PlaceForm({this.node, required this.levelName});

  final PlaceNode? node;
  final String levelName;

  @override
  State<_PlaceForm> createState() => _PlaceFormState();
}

class _PlaceFormState extends State<_PlaceForm> {
  late final _name = TextEditingController(text: widget.node?.name ?? '');
  late final _code = TextEditingController(text: widget.node?.code ?? '');
  late final _price = TextEditingController(text: widget.node?.price?.toStringAsFixed(0) ?? '');
  late final _lat = TextEditingController(text: widget.node?.latitude?.toString() ?? '');
  late final _lng = TextEditingController(text: widget.node?.longitude?.toString() ?? '');
  late bool _active = widget.node?.isActive ?? true;

  @override
  void dispose() {
    for (final c in [_name, _code, _price, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) => c.text.trim().isEmpty ? null : double.tryParse(c.text.trim());

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.node == null ? 'New ${widget.levelName}' : 'Edit ${widget.node!.name}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name'), textCapitalization: TextCapitalization.words),
          TextField(controller: _code, decoration: const InputDecoration(labelText: 'Code (optional)')),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Rate (Rs) — blank uses the parent rate'),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lat,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Latitude (optional)'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _lng,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Longitude (optional)'),
                ),
              ),
            ],
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'), value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final name = _name.text.trim();
              if (name.isEmpty) return;
              Navigator.of(context).pop({
                'name': name,
                'code': _code.text.trim().isEmpty ? null : _code.text.trim(),
                'price': _num(_price),
                'latitude': _num(_lat),
                'longitude': _num(_lng),
                'isActive': _active,
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- routes tab

class _RoutesTab extends ConsumerStatefulWidget {
  const _RoutesTab({required this.data, required this.canEdit});

  final PlacesAdmin data;
  final bool canEdit;

  @override
  ConsumerState<_RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends ConsumerState<_RoutesTab> {
  int _depth = 0;
  String? _fromId;
  bool _bothWays = true;

  String _label(PlaceNode n) {
    final parts = [n.name];
    var pid = n.parentId;
    while (pid != null) {
      final p = widget.data.nodes.where((x) => x.id == pid).firstOrNull;
      if (p == null) break;
      parts.insert(0, p.name);
      pid = p.parentId;
    }
    return parts.join(' › ');
  }

  Future<void> _setPrice(String from, String to, String text) async {
    final price = text.trim().isEmpty ? null : double.tryParse(text.trim());
    if (text.trim().isNotEmpty && price == null) return;
    try {
      await ref.read(placesRepositoryProvider).saveRoute(fromNodeId: from, toNodeId: to, price: price, bidirectional: _bothWays);
      ref.invalidate(_routesProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final depths = widget.data.nodes.map((n) => n.depth).toSet().toList()..sort();
    final places = widget.data.nodes.where((n) => n.depth == _depth).toList()..sort((a, b) => _label(a).compareTo(_label(b)));
    final from = places.where((p) => p.id == _fromId).firstOrNull ?? places.firstOrNull;
    final routes = ref.watch(_routesProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.data.settings.pricingMode != PlacePricingMode.route)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Route rates are used only when list pricing is "Between places" (Settings tab).',
              style: TextStyle(color: context.colors.textMuted),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: depths.contains(_depth) ? _depth : null,
                decoration: const InputDecoration(labelText: 'Level'),
                items: [for (final d in depths) DropdownMenuItem(value: d, child: Text(placeLevelName(widget.data.levels, d)))],
                onChanged: (d) => setState(() {
                  _depth = d ?? 0;
                  _fromId = null;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('from-$_depth'),
                initialValue: from?.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'From'),
                items: [for (final p in places) DropdownMenuItem(value: p.id, child: Text(_label(p), overflow: TextOverflow.ellipsis))],
                onChanged: (id) => setState(() => _fromId = id),
              ),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Same price both ways'),
          value: _bothWays,
          onChanged: widget.canEdit ? (v) => setState(() => _bothWays = v) : null,
        ),
        if (from != null)
          routes.when(
            loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text(_err(e)),
            data: (list) => Column(
              children: [
                for (final to in places)
                  _RouteRow(
                    key: ValueKey('${from.id}>${to.id}'),
                    label: _label(to),
                    route: list.where((r) => r.fromNodeId == from.id && r.toNodeId == to.id).firstOrNull ??
                        list.where((r) => r.bidirectional && r.fromNodeId == to.id && r.toNodeId == from.id).firstOrNull,
                    mirrored: !list.any((r) => r.fromNodeId == from.id && r.toNodeId == to.id),
                    enabled: widget.canEdit,
                    onSubmit: (text) => _setPrice(from.id, to.id, text),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RouteRow extends StatefulWidget {
  const _RouteRow({super.key, required this.label, this.route, required this.mirrored, required this.enabled, required this.onSubmit});

  final String label;
  final PlaceRoute? route;
  final bool mirrored;
  final bool enabled;
  final ValueChanged<String> onSubmit;

  @override
  State<_RouteRow> createState() => _RouteRowState();
}

class _RouteRowState extends State<_RouteRow> {
  late final _c = TextEditingController(text: widget.route?.price.toStringAsFixed(0) ?? '');

  @override
  void didUpdateWidget(covariant _RouteRow old) {
    super.didUpdateWidget(old);
    final next = widget.route?.price.toStringAsFixed(0) ?? '';
    if (old.route?.price != widget.route?.price && _c.text != next) _c.text = next;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(widget.label)),
          SizedBox(
            width: 110,
            child: TextField(
              controller: _c,
              enabled: widget.enabled,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(fontStyle: widget.route != null && widget.mirrored ? FontStyle.italic : null),
              decoration: const InputDecoration(prefixText: 'Rs ', hintText: '—', isDense: true),
              onSubmitted: widget.onSubmit,
              onTapOutside: (_) {
                final current = widget.route?.price.toStringAsFixed(0) ?? '';
                if (_c.text.trim() != current) widget.onSubmit(_c.text);
                FocusScope.of(context).unfocus();
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- settings tab

class _SettingsTab extends ConsumerStatefulWidget {
  const _SettingsTab({required this.data, required this.access});

  final PlacesAdmin data;
  final AdminAccess access;

  @override
  ConsumerState<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<_SettingsTab> {
  late LocationSettings _s = widget.data.settings;
  late List<PlaceLevel> _levels = widget.data.levels.isNotEmpty
      ? [...widget.data.levels]
      : const [
          PlaceLevel(depth: 0, name: 'Zone', isVisible: true, isRequired: true),
          PlaceLevel(depth: 1, name: 'Area', isVisible: true, isRequired: false),
        ];
  bool _saving = false;
  late final _kg = TextEditingController(text: _s.includedWeightKg.toString());
  late final _perKg = TextEditingController(text: _s.extraPerKg.toStringAsFixed(0));

  bool get _canSettings => widget.access.can('location_settings:update');
  bool get _canLevels => widget.access.can('places:update');

  @override
  void dispose() {
    _kg.dispose();
    _perKg.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final repo = ref.read(placesRepositoryProvider);
      if (_canSettings) {
        _s = await repo.updateSettings({
          'mapEnabled': _s.mapEnabled,
          'listEnabled': _s.listEnabled,
          'landmarkEnabled': _s.landmarkEnabled,
          'landmarkRequired': _s.landmarkEnabled && _s.landmarkRequired,
          'pricingMode': _s.pricingMode.json,
          'centerCombine': _s.centerCombine.json,
          'includedWeightKg': double.tryParse(_kg.text.trim()) ?? 0,
          'extraPerKg': double.tryParse(_perKg.text.trim()) ?? 0,
        });
      }
      if (_canLevels) {
        await repo.saveLevels([
          for (var i = 0; i < _levels.length; i++)
            _levels[i].copyWith(depth: i, name: _levels[i].name.trim().isEmpty ? 'Level ${i + 1}' : _levels[i].name.trim()),
        ]);
      }
      ref.invalidate(_placesAdminProvider);
      ref.invalidate(publicPlacesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_err(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  LocationSettings _copy({
    bool? mapEnabled,
    bool? listEnabled,
    bool? landmarkEnabled,
    bool? landmarkRequired,
    PlacePricingMode? pricingMode,
    PlaceCenterCombine? centerCombine,
  }) =>
      LocationSettings(
        mapEnabled: mapEnabled ?? _s.mapEnabled,
        listEnabled: listEnabled ?? _s.listEnabled,
        landmarkEnabled: landmarkEnabled ?? _s.landmarkEnabled,
        landmarkRequired: landmarkRequired ?? _s.landmarkRequired,
        pricingMode: pricingMode ?? _s.pricingMode,
        centerCombine: centerCombine ?? _s.centerCombine,
        includedWeightKg: _s.includedWeightKg,
        extraPerKg: _s.extraPerKg,
      );

  @override
  Widget build(BuildContext context) {
    final cs = _canSettings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        const _Header('How customers enter a location'),
        SwitchListTile(
          title: const Text('Map'),
          subtitle: const Text('Pick on a map — distance pricing'),
          value: _s.mapEnabled,
          onChanged: cs ? (v) => setState(() => _s = _copy(mapEnabled: v)) : null,
        ),
        SwitchListTile(
          title: const Text('Pick from list'),
          subtitle: const Text('Zone → Area → … — list pricing'),
          value: _s.listEnabled,
          onChanged: cs ? (v) => setState(() => _s = _copy(listEnabled: v)) : null,
        ),
        SwitchListTile(
          title: const Text('Nearest landmark box'),
          value: _s.landmarkEnabled,
          onChanged: cs ? (v) => setState(() => _s = _copy(landmarkEnabled: v)) : null,
        ),
        SwitchListTile(
          title: const Text('Landmark required'),
          value: _s.landmarkEnabled && _s.landmarkRequired,
          onChanged: cs && _s.landmarkEnabled ? (v) => setState(() => _s = _copy(landmarkRequired: v)) : null,
        ),
        const _Header('List pricing'),
        RadioGroup<PlacePricingMode>(
          groupValue: _s.pricingMode,
          onChanged: (v) {
            if (cs && v != null) setState(() => _s = _copy(pricingMode: v));
          },
          child: Column(
            children: [
              for (final m in PlacePricingMode.values)
                RadioListTile<PlacePricingMode>(value: m, title: Text(m.label), subtitle: Text(m.hint), enabled: cs),
            ],
          ),
        ),
        if (_s.pricingMode == PlacePricingMode.center)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<PlaceCenterCombine>(
              initialValue: _s.centerCombine,
              decoration: const InputDecoration(labelText: 'When pickup is also from the list'),
              items: [for (final c in PlaceCenterCombine.values) DropdownMenuItem(value: c, child: Text(c.label))],
              onChanged: cs ? (v) => setState(() => _s = _copy(centerCombine: v)) : null,
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _kg,
                  enabled: cs,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Included kg'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _perKg,
                  enabled: cs,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Extra per kg (Rs)'),
                ),
              ),
            ],
          ),
        ),
        const _Header('List levels'),
        for (var i = 0; i < _levels.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('level-$i-${_levels.length}'),
                    initialValue: _levels[i].name,
                    enabled: _canLevels,
                    decoration: InputDecoration(labelText: 'Level ${i + 1}'),
                    onChanged: (v) => _levels[i] = _levels[i].copyWith(name: v),
                  ),
                ),
                Column(
                  children: [
                    const Text('Shown', style: TextStyle(fontSize: 11)),
                    Switch(
                      value: _levels[i].isVisible,
                      onChanged: _canLevels ? (v) => setState(() => _levels[i] = _levels[i].copyWith(isVisible: v)) : null,
                    ),
                  ],
                ),
                Column(
                  children: [
                    const Text('Required', style: TextStyle(fontSize: 11)),
                    Switch(
                      value: _levels[i].isRequired,
                      onChanged: _canLevels ? (v) => setState(() => _levels[i] = _levels[i].copyWith(isRequired: v)) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_canLevels)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: _levels.length >= 10
                      ? null
                      : () => setState(() => _levels = [
                            ..._levels,
                            PlaceLevel(depth: _levels.length, name: '', isVisible: true, isRequired: false),
                          ]),
                  icon: const Icon(LucideIcons.plus),
                  label: const Text('Add level'),
                ),
                if (_levels.length > 1)
                  TextButton(onPressed: () => setState(() => _levels = _levels.sublist(0, _levels.length - 1)), child: const Text('Remove last')),
              ],
            ),
          ),
        const SizedBox(height: 16),
        if (cs || _canLevels)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save settings')),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}
