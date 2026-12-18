import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_places_repository.dart';
import '../../../models/admin_places.dart';
import '../../../models/pagination.dart';
import '../../../models/place.dart';
import '../../../widgets/location_picker.dart';
import '../widgets/admin_data_table.dart';
import '../widgets/undo_redo.dart';

/// Body that recreates / restores [l] (POST or PATCH /places/landmarks).
Map<String, dynamic> landmarkBody(AdminLandmark l) => {
  'name': l.name,
  'type': l.type,
  'customType': l.customType,
  'icon': l.customIcon,
  'placeNodeId': l.placeNodeId,
  'latitude': l.latitude,
  'longitude': l.longitude,
  'notes': l.notes,
  'isActive': l.isActive,
  'sortOrder': l.sortOrder,
};

Map<String, dynamic> _noNulls(Map<String, dynamic> m) => {...m}..removeWhere((_, v) => v == null);

/// Creates a landmark and records an undoable entry.
Future<void> createLandmarkWithUndo(AdminPlacesRepository repo, Map<String, dynamic> body, UndoRedoController? undo) async {
  final clean = _noNulls(body);
  var id = await repo.createLandmark(clean);
  undo?.push(
    UndoEntry(
      'add landmark ${body['name']}',
      undo: () => repo.deleteLandmarks([id]),
      redo: () async => id = await repo.createLandmark(clean),
    ),
  );
}

/// "Zone › Area › …" for a place node.
String placeNodePath(List<PlaceNode> nodes, String? id) {
  if (id == null) return '—';
  final byId = {for (final n in nodes) n.id: n};
  final parts = <String>[];
  String? cur = id;
  while (cur != null) {
    final n = byId[cur];
    if (n == null) break;
    parts.insert(0, n.name);
    cur = n.parentId;
  }
  return parts.isEmpty ? '—' : parts.join(' › ');
}

/// Searchable place picker. Returns `(true, node)`; node null = "No place".
Future<(bool, PlaceNode?)?> pickPlaceNode(BuildContext context, List<PlaceNode> nodes, {bool allowNone = true}) {
  return showModalBottomSheet<(bool, PlaceNode?)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _NodePickerSheet(nodes: nodes, allowNone: allowNone),
  );
}

class _NodePickerSheet extends StatefulWidget {
  const _NodePickerSheet({required this.nodes, required this.allowNone});

  final List<PlaceNode> nodes;
  final bool allowNone;

  @override
  State<_NodePickerSheet> createState() => _NodePickerSheetState();
}

class _NodePickerSheetState extends State<_NodePickerSheet> {
  String _q = '';
  late final _paths = {for (final n in widget.nodes) n.id: placeNodePath(widget.nodes, n.id)};

  @override
  Widget build(BuildContext context) {
    final list = widget.nodes.where((n) => _paths[n.id]!.toLowerCase().contains(_q.toLowerCase())).toList()
      ..sort((a, b) => _paths[a.id]!.compareTo(_paths[b.id]!));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: const InputDecoration(hintText: 'Search places', prefixIcon: Icon(LucideIcons.search, size: 18), isDense: true),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              children: [
                if (widget.allowNone)
                  ListTile(
                    leading: const Icon(LucideIcons.circleSlash),
                    title: const Text('No place (unassigned)'),
                    onTap: () => Navigator.pop(context, (true, null)),
                  ),
                for (final n in list) ListTile(dense: true, title: Text(_paths[n.id]!), onTap: () => Navigator.pop(context, (true, n))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Add / edit a landmark. Returns the request body (or null).
Future<Map<String, dynamic>?> showLandmarkForm(
  BuildContext context, {
  required List<PlaceNode> nodes,
  AdminLandmark? landmark,
  String? name,
  String? placeNodeId,
  double? latitude,
  double? longitude,
  String title = 'Landmark',
  String submitLabel = 'Save',
  bool forApproval = false,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LandmarkForm(
      nodes: nodes,
      landmark: landmark,
      name: name,
      placeNodeId: placeNodeId,
      latitude: latitude,
      longitude: longitude,
      title: title,
      submitLabel: submitLabel,
      forApproval: forApproval,
    ),
  );
}

class _LandmarkForm extends ConsumerStatefulWidget {
  const _LandmarkForm({
    required this.nodes,
    this.landmark,
    this.name,
    this.placeNodeId,
    this.latitude,
    this.longitude,
    required this.title,
    required this.submitLabel,
    required this.forApproval,
  });

  final List<PlaceNode> nodes;
  final AdminLandmark? landmark;
  final String? name;
  final String? placeNodeId;
  final double? latitude;
  final double? longitude;
  final String title;
  final String submitLabel;
  final bool forApproval;

  @override
  ConsumerState<_LandmarkForm> createState() => _LandmarkFormState();
}

class _LandmarkFormState extends ConsumerState<_LandmarkForm> {
  late final _name = TextEditingController(text: widget.landmark?.name ?? widget.name ?? '');
  late final _icon = TextEditingController(text: widget.landmark?.customIcon ?? '');
  late final _notes = TextEditingController(text: widget.landmark?.notes ?? '');
  late final _sort = TextEditingController(text: '${widget.landmark?.sortOrder ?? 0}');
  late final _customType = TextEditingController(text: widget.landmark?.customType ?? '');
  late String _type = widget.landmark?.type ?? 'OTHER';
  late String? _nodeId = widget.landmark?.placeNodeId ?? widget.placeNodeId;
  late double? _lat = widget.landmark?.latitude ?? widget.latitude;
  late double? _lng = widget.landmark?.longitude ?? widget.longitude;
  late bool _active = widget.landmark?.isActive ?? true;

  @override
  void dispose() {
    for (final c in [_name, _icon, _notes, _sort, _customType]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCoords() async {
    final picked = await LocationPicker.pickLocation(
      context,
      allowAll: true,
      initialLocation: _lat == null || _lng == null ? null : PickedLocation(latitude: _lat!, longitude: _lng!, name: _name.text),
    );
    if (picked == null) return;
    setState(() {
      _lat = picked.latitude;
      _lng = picked.longitude;
    });
  }

  Future<void> _pickNode() async {
    final r = await pickPlaceNode(context, widget.nodes);
    if (r == null) return;
    setState(() => _nodeId = r.$2?.id);
  }

  @override
  Widget build(BuildContext context) {
    final types = ref.watch(adminLandmarkTypesProvider).valueOrNull ?? const [];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (widget.landmark?.submittedByName != null)
              Text(
                'Suggested by ${widget.landmark!.submittedByName} (${humanize(widget.landmark!.submittedByRole)})',
                style: TextStyle(fontSize: 12, color: context.colors.textMuted),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: types.any((t) => t.type == _type) ? _type : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final t in types) DropdownMenuItem(value: t.type, child: Text('${t.icon}  ${t.label}'))],
              onChanged: (v) => setState(() => _type = v ?? 'OTHER'),
            ),
            if (_type == 'OTHER')
              TextField(
                controller: _customType,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'What is it?', hintText: 'e.g. Water tank, Statue'),
                textCapitalization: TextCapitalization.sentences,
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _icon,
                    decoration: const InputDecoration(labelText: 'Custom icon (emoji, optional)'),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _sort,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Sort'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.listTree),
              title: const Text('Place'),
              subtitle: Text(_nodeId == null ? 'Unassigned' : placeNodePath(widget.nodes, _nodeId)),
              trailing: const Icon(LucideIcons.chevronRight, size: 16),
              onTap: _pickNode,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.mapPin),
              title: const Text('Coordinates'),
              subtitle: Text(_lat == null ? 'Not set' : '${_lat!.toStringAsFixed(6)}, ${_lng!.toStringAsFixed(6)}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_lat != null)
                    IconButton(onPressed: () => setState(() => _lat = _lng = null), icon: const Icon(LucideIcons.x, size: 16)),
                  const Icon(LucideIcons.chevronRight, size: 16),
                ],
              ),
              onTap: _pickCoords,
            ),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              maxLines: 2,
            ),
            if (!widget.forApproval)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(context, {
                  'name': name,
                  'type': _type,
                  'customType': _type == 'OTHER' && _customType.text.trim().isNotEmpty ? _customType.text.trim() : null,
                  'icon': _icon.text.trim().isEmpty ? null : _icon.text.trim(),
                  'placeNodeId': _nodeId,
                  'latitude': _lat,
                  'longitude': _lng,
                  'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
                  if (!widget.forApproval) 'isActive': _active,
                  if (!widget.forApproval) 'sortOrder': int.tryParse(_sort.text.trim()) ?? 0,
                });
              },
              child: Text(widget.submitLabel),
            ),
          ],
        ),
      ),
    );
  }
}

Widget landmarkStatusPill(BuildContext context, AdminLandmark l) => StatusPill(humanize(l.status), color: statusColor(l.status));

/// Admin landmark table. [nodeId] pins it to one place (and optionally its
/// sub-places); [pendingOnly] makes it the review queue.
class AdminLandmarksTable extends ConsumerStatefulWidget {
  const AdminLandmarksTable({
    super.key,
    required this.nodes,
    this.nodeId,
    this.pendingOnly = false,
    this.canEdit = true,
    this.bottomPadding = 96,
    this.undo,
  });

  final UndoRedoController? undo;
  final List<PlaceNode> nodes;
  final String? nodeId;
  final bool pendingOnly;
  final bool canEdit;
  final double bottomPadding;

  @override
  ConsumerState<AdminLandmarksTable> createState() => AdminLandmarksTableState();
}

class AdminLandmarksTableState extends ConsumerState<AdminLandmarksTable> {
  final _table = AdminTableController();
  Map<String, int> _counts = const {};

  Future<void> refresh() => _table.refresh();

  @override
  void initState() {
    super.initState();
    widget.undo?.applied.addListener(_onApplied);
  }

  @override
  void dispose() {
    widget.undo?.applied.removeListener(_onApplied);
    super.dispose();
  }

  void _onApplied() => _table.refresh();

  Future<Paginated<AdminLandmark>> _fetch(Map<String, dynamic> q) async {
    final params = {...q, if (widget.nodeId != null) 'nodeId': widget.nodeId, if (widget.pendingOnly) 'status': 'PENDING'};
    final (page, counts) = await ref.read(adminPlacesRepositoryProvider).landmarks(params);
    if (mounted && counts.toString() != _counts.toString()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _counts = counts);
      });
    }
    return page;
  }

  Future<void> _run(Future<void> Function() body, [String? done]) async {
    try {
      await body();
      _table.refresh();
      if (done != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  Map<String, dynamic> _clean(Map<String, dynamic> body) => {...body}..removeWhere((k, v) => v == null && k != 'placeNodeId');

  Future<void> add() async {
    final body = await showLandmarkForm(context, nodes: widget.nodes, placeNodeId: widget.nodeId, title: 'New landmark');
    if (body == null) return;
    await _run(() => createLandmarkWithUndo(ref.read(adminPlacesRepositoryProvider), body, widget.undo), 'Landmark added');
  }

  Future<void> _edit(AdminLandmark l) async {
    final body = await showLandmarkForm(context, nodes: widget.nodes, landmark: l, title: 'Edit landmark');
    if (body == null) return;
    final repo = ref.read(adminPlacesRepositoryProvider);
    final next = _clean(body);
    final old = landmarkBody(l);
    await _run(() async {
      await repo.updateLandmark(l.id, next);
      widget.undo?.push(
        UndoEntry('edit landmark ${l.name}', undo: () => repo.updateLandmark(l.id, old), redo: () => repo.updateLandmark(l.id, next)),
      );
    }, 'Saved');
  }

  Future<void> _approve(AdminLandmark l) async {
    final body = await showLandmarkForm(
      context,
      nodes: widget.nodes,
      landmark: l,
      title: 'Approve "${l.name}"',
      submitLabel: 'Approve',
      forApproval: true,
    );
    if (body == null) return;
    await _run(() => ref.read(adminPlacesRepositoryProvider).approveLandmark(l.id, _clean(body)), 'Approved');
  }

  Future<void> _reject(AdminLandmark l) async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Reject "${l.name}"?'),
        content: TextField(
          controller: c,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: const Text('Reject', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (reason == null) return;
    await _run(() => ref.read(adminPlacesRepositoryProvider).rejectLandmark(l.id, reason: reason), 'Rejected');
  }

  Future<void> _delete(AdminLandmark l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete "${l.name}"?'),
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
    final repo = ref.read(adminPlacesRepositoryProvider);
    final snapshot = _noNulls(landmarkBody(l));
    await _run(() async {
      await repo.deleteLandmarks([l.id]);
      var id = l.id;
      widget.undo?.push(
        UndoEntry(
          'delete landmark ${l.name}',
          undo: () async => id = await repo.createLandmark(snapshot),
          redo: () => repo.deleteLandmarks([id]),
        ),
      );
    }, 'Deleted');
  }

  Widget _actions(BuildContext context, AdminLandmark l) {
    if (!widget.canEdit) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      onSelected: (v) => switch (v) {
        'approve' => _approve(l),
        'reject' => _reject(l),
        'edit' => _edit(l),
        'toggle' => _run(() async {
          final repo = ref.read(adminPlacesRepositoryProvider);
          await repo.updateLandmark(l.id, {'isActive': !l.isActive});
          widget.undo?.push(
            UndoEntry(
              '${l.isActive ? 'deactivate' : 'activate'} ${l.name}',
              undo: () => repo.updateLandmark(l.id, {'isActive': l.isActive}),
              redo: () => repo.updateLandmark(l.id, {'isActive': !l.isActive}),
            ),
          );
        }),
        'delete' => _delete(l),
        _ => null,
      },
      itemBuilder: (_) => [
        if (l.status != 'APPROVED') const PopupMenuItem(value: 'approve', child: Text('Approve…')),
        if (l.status == 'PENDING') const PopupMenuItem(value: 'reject', child: Text('Reject…')),
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        if (l.status == 'APPROVED') PopupMenuItem(value: 'toggle', child: Text(l.isActive ? 'Deactivate' : 'Activate')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final types = ref.watch(adminLandmarkTypesProvider).valueOrNull ?? const [];
    return AdminDataTable<AdminLandmark>(
      controller: _table,
      bottomPadding: widget.bottomPadding,
      fetch: _fetch,
      searchHint: 'Search landmarks',
      initialSortBy: widget.pendingOnly ? 'createdAt' : 'name',
      initialSortDir: widget.pendingOnly ? 'desc' : 'asc',
      initialFilters: widget.nodeId != null ? const {'includeChildren': 'true'} : const {},
      header: !widget.pendingOnly && _counts.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(
                spacing: 6,
                children: [for (final e in _counts.entries) StatusPill('${humanize(e.key)}: ${e.value}', color: statusColor(e.key))],
              ),
            )
          : null,
      quickFilters: widget.pendingOnly
          ? const [
              AdminQuickFilter('All sources', {'source': null}),
              AdminQuickFilter('Customers', {'source': 'CUSTOMER'}),
              AdminQuickFilter('Riders', {'source': 'RIDER'}),
            ]
          : const [
              AdminQuickFilter('All', {'status': null}),
              AdminQuickFilter('Approved', {'status': 'APPROVED'}),
              AdminQuickFilter('Pending', {'status': 'PENDING'}),
              AdminQuickFilter('Rejected', {'status': 'REJECTED'}),
            ],
      filterFields: [
        if (!widget.pendingOnly)
          const AdminFilterField.choice('status', 'Status', [
            AdminFilterOption('PENDING', 'Pending'),
            AdminFilterOption('APPROVED', 'Approved'),
            AdminFilterOption('REJECTED', 'Rejected'),
          ]),
        const AdminFilterField.choice('source', 'Source', [
          AdminFilterOption('ADMIN', 'Admin'),
          AdminFilterOption('CUSTOMER', 'Customer'),
          AdminFilterOption('RIDER', 'Rider'),
          AdminFilterOption('IMPORT', 'Import'),
        ]),
        AdminFilterField.choice('type', 'Type', [for (final t in types) AdminFilterOption(t.type, '${t.icon} ${t.label}')]),
        if (widget.nodeId != null)
          const AdminFilterField.boolean('includeChildren', 'Sub-places', yes: 'Include', no: 'This place only')
        else
          const AdminFilterField.choice('nodeId', 'Place', [AdminFilterOption('none', 'Unassigned only')]),
      ],
      onRowTap: widget.canEdit ? (l) => l.status == 'PENDING' ? _approve(l) : _edit(l) : null,
      rowActions: _actions,
      compactLeading: (context, l) => Text(l.icon, style: const TextStyle(fontSize: 22)),
      compactTitle: (l) => l.name,
      compactSubtitle: (l) => [
        l.typeLabel ?? l.customType ?? humanize(l.type),
        l.placePath ?? 'Unassigned',
        if (l.submittedByName != null) 'by ${l.submittedByName}',
        if (l.usageCount > 0) 'used ${l.usageCount}×',
        if (!l.isActive) 'inactive',
        if (l.rejectionReason != null) 'rejected: ${l.rejectionReason}',
      ].join(' · '),
      compactTrailing: landmarkStatusPill,
      columns: [
        AdminColumn('', text: (l) => l.icon, maxWidth: 40),
        AdminColumn('Name', text: (l) => l.name, sortKey: 'name'),
        AdminColumn('Type', text: (l) => l.typeLabel ?? l.customType ?? humanize(l.type), sortKey: 'type'),
        AdminColumn('Place', text: (l) => l.placePath ?? 'Unassigned', maxWidth: 240),
        AdminColumn('Source', text: (l) => humanize(l.source)),
        AdminColumn('By', text: (l) => l.submittedByName ?? '—'),
        AdminColumn('Used', text: (l) => '${l.usageCount}', sortKey: 'usageCount', numeric: true),
        AdminColumn(
          'Coords',
          text: (l) => l.latitude == null ? '—' : '${l.latitude!.toStringAsFixed(4)}, ${l.longitude!.toStringAsFixed(4)}',
        ),
        AdminColumn('Added', text: (l) => fmtDate(l.createdAt), sortKey: 'createdAt'),
        AdminColumn('Status', text: (l) => humanize(l.status), cell: landmarkStatusPill, sortKey: 'status'),
      ],
    );
  }
}

/// Landmarks of one place node (and its sub-places): add / edit / delete.
class AdminNodeLandmarksPage extends ConsumerWidget {
  const AdminNodeLandmarksPage({super.key, required this.node, required this.nodes, this.canEdit = true, this.undo});

  final UndoRedoController? undo;

  final PlaceNode node;
  final List<PlaceNode> nodes;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = GlobalKey<AdminLandmarksTableState>();
    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text('Landmarks · ${placeNodePath(nodes, node.id)}'),
        actions: [if (undo != null) UndoRedoButtons(controller: undo!)],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              heroTag: 'add-node-landmark',
              onPressed: () => key.currentState?.add(),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              icon: const Icon(LucideIcons.plus),
              label: const Text('Add landmark'),
            )
          : null,
      body: AdminLandmarksTable(key: key, nodes: nodes, nodeId: node.id, canEdit: canEdit, undo: undo),
    );
    return undo == null ? scaffold : UndoRedoShortcuts(controller: undo!, child: scaffold);
  }
}

/// Review queue: pending suggestions + landmarks customers typed on orders.
class AdminLandmarkReviewTab extends ConsumerStatefulWidget {
  const AdminLandmarkReviewTab({super.key, required this.nodes, required this.canEdit, this.undo});

  final UndoRedoController? undo;

  final List<PlaceNode> nodes;
  final bool canEdit;

  @override
  ConsumerState<AdminLandmarkReviewTab> createState() => _AdminLandmarkReviewTabState();
}

class _AdminLandmarkReviewTabState extends ConsumerState<AdminLandmarkReviewTab> {
  bool _typed = false;
  Future<List<AdminLandmarkSuggestion>>? _suggestions;

  void _loadTyped() => setState(() => _suggestions = ref.read(adminPlacesRepositoryProvider).orderSuggestions());

  Future<void> _accept(AdminLandmarkSuggestion s) async {
    final body = await showLandmarkForm(
      context,
      nodes: widget.nodes,
      name: s.name,
      placeNodeId: s.placeNodeId,
      latitude: s.latitude,
      longitude: s.longitude,
      title: 'Add "${s.name}" to the list',
      submitLabel: 'Add landmark',
    );
    if (body == null) return;
    try {
      await createLandmarkWithUndo(ref.read(adminPlacesRepositoryProvider), body, widget.undo);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Landmark added')));
      _loadTyped();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Suggestions'), icon: Icon(LucideIcons.inbox, size: 16)),
              ButtonSegment(value: true, label: Text('Typed by customers'), icon: Icon(LucideIcons.keyboard, size: 16)),
            ],
            selected: {_typed},
            onSelectionChanged: (s) {
              setState(() => _typed = s.first);
              if (_typed && _suggestions == null) _loadTyped();
            },
          ),
        ),
        Expanded(
          child: !_typed
              ? AdminLandmarksTable(nodes: widget.nodes, pendingOnly: true, canEdit: widget.canEdit, bottomPadding: 32, undo: widget.undo)
              : FutureBuilder<List<AdminLandmarkSuggestion>>(
                  future: _suggestions,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                    if (snap.hasError) return Center(child: Text(adminError(snap.error!)));
                    final list = snap.data ?? const [];
                    return RefreshIndicator(
                      onRefresh: () async => _loadTyped(),
                      child: list.isEmpty
                          ? ListView(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Center(
                                    child: Text('No typed landmarks waiting.', style: TextStyle(color: context.colors.textMuted)),
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final s = list[i];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(s.name),
                                  subtitle: Text(
                                    [s.placePath ?? 'No place', 'typed ${s.count}×', if (s.latitude != null) 'has coordinates'].join(' · '),
                                  ),
                                  trailing: widget.canEdit
                                      ? FilledButton.tonal(onPressed: () => _accept(s), child: const Text('Accept'))
                                      : null,
                                );
                              },
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
