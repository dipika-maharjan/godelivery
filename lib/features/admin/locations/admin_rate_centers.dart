import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_places_repository.dart';
import '../../../data/places_repository.dart';
import '../../../models/admin_places.dart';
import '../../../models/place.dart';
import '../../../widgets/location_picker.dart';
import '../widgets/admin_data_table.dart';
import '../widgets/undo_redo.dart';
import 'admin_landmarks.dart';

Map<String, dynamic> centerBody(AdminRateCenter c) => {
  'name': c.name,
  'code': c.code,
  'addressLine': c.addressLine,
  'latitude': c.latitude,
  'longitude': c.longitude,
  'baseCharge': c.baseCharge,
  'perKmCharge': c.perKmCharge,
  'minCharge': c.minCharge,
  'maxCharge': c.maxCharge,
  'roundTo': c.roundTo,
  'isDefault': c.isDefault,
  'isActive': c.isActive,
  'notes': c.notes,
};

/// Rate centres: CRUD, default, apply rates (preview, then confirm).
class AdminRateCentersTab extends ConsumerStatefulWidget {
  const AdminRateCentersTab({super.key, required this.data, required this.canEdit, required this.onChanged, this.undo});

  final PlacesAdmin data;
  final bool canEdit;
  final VoidCallback onChanged;
  final UndoRedoController? undo;

  @override
  ConsumerState<AdminRateCentersTab> createState() => _AdminRateCentersTabState();
}

class _AdminRateCentersTabState extends ConsumerState<AdminRateCentersTab> {
  AdminPlacesRepository get _repo => ref.read(adminPlacesRepositoryProvider);

  void _refresh() {
    ref.invalidate(adminRateCentersProvider);
    ref.invalidate(adminNodeCentersProvider);
    widget.onChanged();
  }

  Future<void> _run(Future<void> Function() body, [String? done]) async {
    try {
      await body();
      _refresh();
      if (done != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  Future<void> _edit([AdminRateCenter? c]) async {
    final body = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CenterForm(center: c),
    );
    if (body == null) return;
    await _run(() async {
      final saved = await _repo.saveCenter(c?.id, body);
      if (c == null) {
        var id = saved.id;
        widget.undo?.push(
          UndoEntry(
            'add centre ${saved.name}',
            undo: () => _repo.deleteCenter(id),
            redo: () async => id = (await _repo.saveCenter(null, body)).id,
          ),
        );
      } else {
        final old = centerBody(c);
        widget.undo?.push(
          UndoEntry('edit centre ${c.name}', undo: () => _repo.saveCenter(c.id, old), redo: () => _repo.saveCenter(c.id, body)),
        );
      }
    }, 'Saved');
  }

  Future<void> _delete(AdminRateCenter c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete "${c.name}"?'),
        content: Text('${c.nodeCount} place(s) use it; they fall back to the default centre.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      // Snapshot which places use it, so undo can relink them.
      final links = await _repo.nodeCenters();
      final linked = [
        for (final e in links.entries)
          if (e.value == c.id) e.key,
      ];
      final body = centerBody(c);
      await _repo.deleteCenter(c.id);
      var id = c.id;
      widget.undo?.push(
        UndoEntry(
          'delete centre ${c.name}',
          undo: () async {
            id = (await _repo.saveCenter(null, body)).id;
            if (linked.isNotEmpty) await _repo.setNodeCenter(linked, id);
          },
          redo: () => _repo.deleteCenter(id),
        ),
      );
    }, 'Deleted');
  }

  Future<void> _apply(AdminRateCenter c) async {
    final opts = await showDialog<(bool, bool, bool)>(
      context: context,
      builder: (d) {
        var onlyEmpty = false;
        var assign = false;
        var linkedOnly = c.nodeCount > 0;
        return StatefulBuilder(
          builder: (d, setState) => AlertDialog(
            title: Text('Apply rates from ${c.name}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Rate = ${c.baseCharge.toStringAsFixed(0)} + ${c.perKmCharge.toStringAsFixed(0)}/km, rounded up to ${c.roundTo.toStringAsFixed(0)}'
                  '${c.minCharge != null ? ', min ${c.minCharge!.toStringAsFixed(0)}' : ''}'
                  '${c.maxCharge != null ? ', max ${c.maxCharge!.toStringAsFixed(0)}' : ''}.',
                  style: const TextStyle(fontSize: 13),
                ),
                if (c.nodeCount > 0)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: linkedOnly,
                    title: Text('Only the ${c.nodeCount} place(s) linked to this centre'),
                    onChanged: (v) => setState(() => linkedOnly = v ?? false),
                  ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: onlyEmpty,
                  title: const Text('Only places without their own rate'),
                  onChanged: (v) => setState(() => onlyEmpty = v ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: assign,
                  title: const Text('Also link places to this centre'),
                  onChanged: (v) => setState(() => assign = v ?? false),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(d, (onlyEmpty, assign, linkedOnly)), child: const Text('Preview')),
            ],
          ),
        );
      },
    );
    if (opts == null) return;
    final (onlyEmpty, assign, linkedOnly) = opts;
    List<String>? nodeIds;
    Map<String, String?> oldLinks = const {};
    try {
      oldLinks = await _repo.nodeCenters();
      if (linkedOnly)
        nodeIds = [
          for (final e in oldLinks.entries)
            if (e.value == c.id) e.key,
        ];
      final preview = await _repo.applyRates(c.id, nodeIds: nodeIds, onlyEmpty: onlyEmpty, assign: assign, dryRun: true);
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('${preview.items.length} place(s) will change'),
          content: SizedBox(
            width: 520,
            height: 400,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (preview.skipped > 0)
                  Text('${preview.skipped} skipped (no coordinates).', style: TextStyle(color: context.colors.textMuted, fontSize: 12)),
                Expanded(
                  child: SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columnSpacing: 16,
                        columns: const [
                          DataColumn(label: Text('Place')),
                          DataColumn(label: Text('km'), numeric: true),
                          DataColumn(label: Text('Old'), numeric: true),
                          DataColumn(label: Text('New'), numeric: true),
                        ],
                        rows: [
                          for (final i in preview.items)
                            DataRow(
                              cells: [
                                DataCell(
                                  Text(
                                    placeNodePath(widget.data.nodes, i.nodeId) == '—' ? i.name : placeNodePath(widget.data.nodes, i.nodeId),
                                  ),
                                ),
                                DataCell(Text(i.distanceKm?.toStringAsFixed(1) ?? '—')),
                                DataCell(Text(i.oldPrice?.toStringAsFixed(0) ?? '—')),
                                DataCell(Text(i.newPrice?.toStringAsFixed(0) ?? '—', style: const TextStyle(fontWeight: FontWeight.w700))),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            FilledButton(onPressed: preview.items.isEmpty ? null : () => Navigator.pop(d, true), child: const Text('Apply')),
          ],
        ),
      );
      if (confirm != true) return;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
      return;
    }
    await _run(() async {
      final result = await _repo.applyRates(c.id, nodeIds: nodeIds, onlyEmpty: onlyEmpty, assign: assign, dryRun: false);
      final places = ref.read(placesRepositoryProvider);
      final items = result.items;
      widget.undo?.push(
        UndoEntry(
          'apply rates from ${c.name}',
          undo: () async {
            await places.patch([
              for (final i in items) {'id': i.nodeId, 'price': i.oldPrice, if (assign) 'rateCenterId': oldLinks[i.nodeId]},
            ]);
          },
          redo: () => _repo.applyRates(c.id, nodeIds: nodeIds, onlyEmpty: onlyEmpty, assign: assign, dryRun: false),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${result.updated} rate(s) updated, ${result.skipped} skipped')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final centers = ref.watch(adminRateCentersProvider);
    return Scaffold(
      floatingActionButton: widget.canEdit
          ? FloatingActionButton.extended(
              heroTag: 'add-centre',
              onPressed: () => _edit(),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              icon: const Icon(LucideIcons.plus),
              label: const Text('Add centre'),
            )
          : null,
      body: centers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(adminError(e))),
        data: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(adminRateCentersProvider.future),
          child: list.isEmpty
              ? ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'No rate centres yet. A centre is a point (e.g. your office) from which place rates are worked out by distance.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.colors.textMuted),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final c = list[i];
                    return Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: context.colors.border),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                c.name,
                                style: TextStyle(fontWeight: FontWeight.w700, decoration: c.isActive ? null : TextDecoration.lineThrough),
                              ),
                            ),
                            if (c.isDefault)
                              const Padding(
                                padding: EdgeInsets.only(left: 6),
                                child: StatusPill('Default', color: AppColors.success),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          [
                            'Rs ${c.baseCharge.toStringAsFixed(0)} + ${c.perKmCharge.toStringAsFixed(0)}/km',
                            if (c.minCharge != null) 'min ${c.minCharge!.toStringAsFixed(0)}',
                            if (c.maxCharge != null) 'max ${c.maxCharge!.toStringAsFixed(0)}',
                            '${c.nodeCount} place(s)',
                            ?c.addressLine,
                          ].join(' · '),
                        ),
                        onTap: widget.canEdit ? () => _edit(c) : null,
                        trailing: widget.canEdit
                            ? PopupMenuButton<String>(
                                onSelected: (v) => switch (v) {
                                  'apply' => _apply(c),
                                  'edit' => _edit(c),
                                  'default' => _run(() async {
                                    await _repo.saveCenter(c.id, {'isDefault': true});
                                    final prev = list.where((x) => x.isDefault).firstOrNull;
                                    widget.undo?.push(
                                      UndoEntry(
                                        'make ${c.name} default',
                                        undo: () async {
                                          if (prev != null) {
                                            await _repo.saveCenter(prev.id, {'isDefault': true});
                                          } else {
                                            await _repo.saveCenter(c.id, {'isDefault': false});
                                          }
                                        },
                                        redo: () => _repo.saveCenter(c.id, {'isDefault': true}),
                                      ),
                                    );
                                  }),
                                  'delete' => _delete(c),
                                  _ => null,
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'apply', child: Text('Apply rates…')),
                                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                  if (!c.isDefault) const PopupMenuItem(value: 'default', child: Text('Make default')),
                                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                                ],
                              )
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _CenterForm extends StatefulWidget {
  const _CenterForm({this.center});

  final AdminRateCenter? center;

  @override
  State<_CenterForm> createState() => _CenterFormState();
}

class _CenterFormState extends State<_CenterForm> {
  late final c = widget.center;
  late final _name = TextEditingController(text: c?.name ?? '');
  late final _code = TextEditingController(text: c?.code ?? '');
  late final _address = TextEditingController(text: c?.addressLine ?? '');
  late final _base = TextEditingController(text: c == null ? '' : c!.baseCharge.toStringAsFixed(0));
  late final _perKm = TextEditingController(text: c == null ? '' : c!.perKmCharge.toStringAsFixed(0));
  late final _min = TextEditingController(text: c?.minCharge?.toStringAsFixed(0) ?? '');
  late final _max = TextEditingController(text: c?.maxCharge?.toStringAsFixed(0) ?? '');
  late final _round = TextEditingController(text: c == null ? '5' : c!.roundTo.toStringAsFixed(0));
  late final _notes = TextEditingController(text: c?.notes ?? '');
  late double? _lat = c?.latitude;
  late double? _lng = c?.longitude;
  late bool _default = c?.isDefault ?? false;
  late bool _active = c?.isActive ?? true;

  @override
  void dispose() {
    for (final x in [_name, _code, _address, _base, _perKm, _min, _max, _round, _notes]) {
      x.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController x) => x.text.trim().isEmpty ? null : double.tryParse(x.text.trim());

  Future<void> _pick() async {
    final picked = await LocationPicker.pickLocation(
      context,
      allowAll: true,
      initialLocation: _lat == null ? null : PickedLocation(latitude: _lat!, longitude: _lng!, name: _name.text),
    );
    if (picked == null) return;
    setState(() {
      _lat = picked.latitude;
      _lng = picked.longitude;
      if (_address.text.trim().isEmpty && picked.address != null) _address.text = picked.address!;
    });
  }

  Widget _num(TextEditingController x, String label) => Expanded(
    child: TextField(
      controller: x,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(c == null ? 'New rate centre' : 'Edit ${c!.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              textCapitalization: TextCapitalization.words,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    decoration: const InputDecoration(labelText: 'Code (optional)'),
                  ),
                ),
              ],
            ),
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Address (optional)'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.mapPin),
              title: const Text('Centre point'),
              subtitle: Text(_lat == null ? 'Pick on map (required)' : '${_lat!.toStringAsFixed(6)}, ${_lng!.toStringAsFixed(6)}'),
              trailing: const Icon(LucideIcons.chevronRight, size: 16),
              onTap: _pick,
            ),
            Row(children: [_num(_base, 'Base (Rs)'), const SizedBox(width: 12), _num(_perKm, 'Per km (Rs)')]),
            Row(
              children: [
                _num(_min, 'Min (Rs)'),
                const SizedBox(width: 12),
                _num(_max, 'Max (Rs)'),
                const SizedBox(width: 12),
                _num(_round, 'Round up to'),
              ],
            ),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Default centre'),
              value: _default,
              onChanged: (v) => setState(() => _default = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                if (_name.text.trim().isEmpty || _lat == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Name and centre point are required.')));
                  return;
                }
                Navigator.pop(context, {
                  'name': _name.text.trim(),
                  'code': _code.text.trim().isEmpty ? null : _code.text.trim(),
                  'addressLine': _address.text.trim().isEmpty ? null : _address.text.trim(),
                  'latitude': _lat,
                  'longitude': _lng,
                  'baseCharge': _n(_base) ?? 0,
                  'perKmCharge': _n(_perKm) ?? 0,
                  'minCharge': _n(_min),
                  'maxCharge': _n(_max),
                  'roundTo': _n(_round) ?? 1,
                  'isDefault': _default,
                  'isActive': _active,
                  'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
                });
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
