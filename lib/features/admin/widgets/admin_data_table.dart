import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/riders_repository.dart';
import '../../../models/pagination.dart';
import '../../../models/rider.dart';

/// One column of an [AdminDataTable].
class AdminColumn<T> {
  const AdminColumn(this.label, {required this.text, this.cell, this.sortKey, this.numeric = false, this.maxWidth = 220});

  final String label;

  /// Plain text of the cell (used on phones and as the default cell).
  final String Function(T row) text;

  /// Optional richer cell (badges, icons) for the wide table.
  final Widget Function(BuildContext context, T row)? cell;

  /// API `sortBy` value; null = not sortable.
  final String? sortKey;
  final bool numeric;
  final double maxWidth;
}

class AdminFilterOption {
  const AdminFilterOption(this.value, this.label);

  final String value;
  final String label;
}

enum AdminFilterKind { choice, boolean, dateRange, numberRange, text, rider }

/// A field in the "Advanced filters" sheet. Values are sent as query params.
class AdminFilterField {
  const AdminFilterField.choice(this.key, this.label, this.options, {this.multi = false})
    : kind = AdminFilterKind.choice,
      key2 = null,
      yes = 'Yes',
      no = 'No';

  const AdminFilterField.boolean(this.key, this.label, {this.yes = 'Yes', this.no = 'No'})
    : kind = AdminFilterKind.boolean,
      key2 = null,
      options = const [],
      multi = false;

  /// [key] = from, [key2] = to (YYYY-MM-DD).
  const AdminFilterField.dateRange(this.key, String this.key2, this.label)
    : kind = AdminFilterKind.dateRange,
      options = const [],
      multi = false,
      yes = 'Yes',
      no = 'No';

  /// [key] = min, [key2] = max.
  const AdminFilterField.numberRange(this.key, String this.key2, this.label)
    : kind = AdminFilterKind.numberRange,
      options = const [],
      multi = false,
      yes = 'Yes',
      no = 'No';

  const AdminFilterField.text(this.key, this.label)
    : kind = AdminFilterKind.text,
      key2 = null,
      options = const [],
      multi = false,
      yes = 'Yes',
      no = 'No';

  const AdminFilterField.rider(this.key, this.label)
    : kind = AdminFilterKind.rider,
      key2 = null,
      options = const [],
      multi = false,
      yes = 'Yes',
      no = 'No';

  final AdminFilterKind kind;
  final String key;
  final String? key2;
  final String label;
  final List<AdminFilterOption> options;

  /// Choice sent as a comma list (e.g. `statuses`).
  final bool multi;
  final String yes;
  final String no;

  List<String> get keys => [key, ?key2];
}

/// A one-tap filter chip: sets [params] (null value = remove the key).
class AdminQuickFilter {
  const AdminQuickFilter(this.label, this.params);

  final String label;
  final Map<String, String?> params;
}

/// Lets a page refresh the table or read its current query.
class AdminTableController {
  _AdminDataTableState<dynamic>? _state;

  Future<void> refresh() async => _state?._load();

  /// Current query params (filters, q, sort) without paging.
  Map<String, dynamic> get query => _state?._query(paging: false) ?? const {};
}

String adminError(Object e) => e is ApiException ? e.message : 'Something went wrong.';

String humanize(String? value) {
  if (value == null || value.isEmpty) return '—';
  final s = value.replaceAll('_', ' ').toLowerCase();
  return s[0].toUpperCase() + s.substring(1);
}

/// Timestamp in Nepal time with time of day ("12 Dec 2026, 3:42 PM");
/// `time: false` only for true calendar dates.
String fmtDate(DateTime? d, {bool time = true}) => time ? formatDateTime(d) : formatDateOnly(d);

DateTime? parseDate(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// Filterable, sortable, paginated admin list: a horizontally scrolling
/// [DataTable] on wide screens, compact rows on phones.
class AdminDataTable<T> extends ConsumerStatefulWidget {
  const AdminDataTable({
    super.key,
    required this.fetch,
    required this.columns,
    this.controller,
    this.searchHint = 'Search',
    this.searchKey = 'q',
    this.quickFilters = const [],
    this.filterFields = const [],
    this.initialFilters = const {},
    this.initialSortBy,
    this.initialSortDir = 'desc',
    this.pageSize = 25,
    this.onRowTap,
    this.onRowLongPress,
    this.isSelected,
    this.rowActions,
    this.compactTitle,
    this.compactSubtitle,
    this.compactTrailing,
    this.compactLeading,
    this.header,
    this.emptyText = 'Nothing matches these filters.',
    this.bottomPadding = 24,
    this.showSearch = true,
    this.shrinkWrap = false,
  });

  final Future<Paginated<T>> Function(Map<String, dynamic> query) fetch;
  final List<AdminColumn<T>> columns;
  final AdminTableController? controller;
  final String searchHint;
  final String searchKey;
  final List<AdminQuickFilter> quickFilters;
  final List<AdminFilterField> filterFields;
  final Map<String, String> initialFilters;
  final String? initialSortBy;
  final String initialSortDir;
  final int pageSize;
  final void Function(T row)? onRowTap;
  final void Function(T row)? onRowLongPress;
  final bool Function(T row)? isSelected;

  /// Trailing actions per row (icon buttons / menus).
  final Widget Function(BuildContext context, T row)? rowActions;

  /// Phone-row overrides. Defaults use the first columns.
  final String Function(T row)? compactTitle;
  final String Function(T row)? compactSubtitle;
  final Widget Function(BuildContext context, T row)? compactTrailing;
  final Widget Function(BuildContext context, T row)? compactLeading;

  /// Widget shown above the search box (stats, buttons).
  final Widget? header;
  final String emptyText;
  final double bottomPadding;
  final bool showSearch;

  /// For embedding inside another scroll view (rider profile tabs).
  final bool shrinkWrap;

  @override
  ConsumerState<AdminDataTable<T>> createState() => _AdminDataTableState<T>();
}

class _AdminDataTableState<T> extends ConsumerState<AdminDataTable<T>> {
  final _search = TextEditingController();
  Timer? _debounce;
  late Map<String, String> _filters = {...widget.initialFilters};
  final Map<String, String> _labels = {};
  late String? _sortBy = widget.initialSortBy;
  late String _sortDir = widget.initialSortDir;
  int _page = 1;
  late int _pageSize = widget.pageSize;
  Paginated<T>? _result;
  bool _loading = false;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _load();
  }

  @override
  void didUpdateWidget(covariant AdminDataTable<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.controller?._state = this;
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Map<String, dynamic> _query({bool paging = true}) => {
    if (paging) 'page': _page,
    if (paging) 'pageSize': _pageSize,
    if (_search.text.trim().isNotEmpty) widget.searchKey: _search.text.trim(),
    if (_sortBy != null) 'sortBy': _sortBy,
    if (_sortBy != null) 'sortDir': _sortDir,
    ..._filters,
  };

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() => _loading = true);
    try {
      final result = await widget.fetch(_query());
      if (!mounted || seq != _seq) return;
      setState(() {
        _result = result;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() => _error = adminError(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  void _reload({bool resetPage = true}) {
    if (resetPage) _page = 1;
    _load();
  }

  void _sort(String key) {
    setState(() {
      if (_sortBy == key) {
        _sortDir = _sortDir == 'asc' ? 'desc' : 'asc';
      } else {
        _sortBy = key;
        _sortDir = 'desc';
      }
    });
    _reload();
  }

  bool _quickSelected(AdminQuickFilter q) =>
      q.params.entries.every((e) => e.value == null ? !_filters.containsKey(e.key) : _filters[e.key] == e.value);

  void _applyQuick(AdminQuickFilter q) {
    setState(() {
      final keys = widget.quickFilters.expand((f) => f.params.keys).toSet();
      for (final k in keys) {
        _filters.remove(k);
      }
      q.params.forEach((k, v) {
        if (v != null) _filters[k] = v;
      });
    });
    _reload();
  }

  String _display(AdminFilterField f) {
    switch (f.kind) {
      case AdminFilterKind.choice:
        final raw = _filters[f.key]!;
        final parts = raw.split(',').map((v) => f.options.where((o) => o.value == v).firstOrNull?.label ?? humanize(v));
        return parts.join(', ');
      case AdminFilterKind.boolean:
        return _filters[f.key] == 'true' ? f.yes : f.no;
      case AdminFilterKind.dateRange:
      case AdminFilterKind.numberRange:
        final a = _filters[f.key];
        final b = _filters[f.key2!];
        if (a != null && b != null) return '$a – $b';
        if (a != null) return '≥ $a';
        return '≤ $b';
      case AdminFilterKind.text:
        return _filters[f.key]!;
      case AdminFilterKind.rider:
        return _labels[f.key] ?? 'Selected';
    }
  }

  List<(AdminFilterField, String)> get _activeChips => [
    for (final f in widget.filterFields)
      if (f.keys.any(_filters.containsKey)) (f, _display(f)),
  ];

  Future<void> _openAdvanced() async {
    final result = await showModalBottomSheet<(Map<String, String>, Map<String, String>)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AdvancedFiltersSheet(fields: widget.filterFields, values: _filters, labels: _labels),
    );
    if (result == null) return;
    setState(() {
      _filters = result.$1;
      _labels
        ..clear()
        ..addAll(result.$2);
    });
    _reload();
  }

  void _clearAll() {
    setState(() {
      _filters = {};
      _labels.clear();
      _search.clear();
    });
    _reload();
  }

  Future<void> _pickSort() async {
    final sortable = widget.columns.where((c) => c.sortKey != null).toList();
    final key = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final c in sortable)
              ListTile(
                title: Text(c.label),
                trailing: _sortBy == c.sortKey ? Icon(_sortDir == 'asc' ? LucideIcons.arrowUp : LucideIcons.arrowDown, size: 16) : null,
                onTap: () => Navigator.pop(context, c.sortKey),
              ),
          ],
        ),
      ),
    );
    if (key != null) _sort(key);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final result = _result;
    final hasFilters = _filters.isNotEmpty || _search.text.isNotEmpty;
    final controls = <Widget>[
      ?widget.header,
      if (widget.showSearch)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: widget.searchHint,
                    isDense: true,
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(LucideIcons.x, size: 16),
                            onPressed: () {
                              _search.clear();
                              _reload();
                            },
                          ),
                  ),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 350), _reload);
                  },
                  onSubmitted: (_) => _reload(),
                ),
              ),
              if (widget.filterFields.isNotEmpty)
                IconButton(
                  tooltip: 'Advanced filters',
                  onPressed: _openAdvanced,
                  icon: Badge(
                    isLabelVisible: _activeChips.isNotEmpty,
                    label: Text('${_activeChips.length}'),
                    child: const Icon(LucideIcons.slidersHorizontal),
                  ),
                ),
              if (!wide && widget.columns.any((c) => c.sortKey != null))
                IconButton(tooltip: 'Sort', onPressed: _pickSort, icon: const Icon(LucideIcons.arrowUpDown)),
            ],
          ),
        ),
      if (widget.quickFilters.isNotEmpty)
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            children: [
              for (final q in widget.quickFilters)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(label: Text(q.label), selected: _quickSelected(q), onSelected: (_) => _applyQuick(q)),
                ),
            ],
          ),
        ),
      if (_activeChips.isNotEmpty || (!widget.showSearch && hasFilters))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (f, label) in _activeChips)
                InputChip(
                  label: Text('${f.label}: $label', style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () {
                    setState(() {
                      for (final k in f.keys) {
                        _filters.remove(k);
                      }
                      _labels.remove(f.key);
                    });
                    _reload();
                  },
                ),
              TextButton(onPressed: _clearAll, child: const Text('Clear all')),
            ],
          ),
        ),
      if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
    ];

    Widget body;
    if (result == null && _error != null) {
      body = _Message(text: _error!, onRetry: _load);
    } else if (result == null) {
      body = const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (result.data.isEmpty) {
      body = _Message(text: _error ?? widget.emptyText, onRetry: _error == null ? null : _load);
    } else if (wide) {
      body = _wideTable(context, result.data);
    } else {
      body = Column(children: [for (final row in result.data) _compactRow(context, row)]);
    }

    final footer = result == null ? const SizedBox.shrink() : _footer(context, result.meta);

    if (widget.shrinkWrap) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...controls, body, footer]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: widget.bottomPadding),
        children: [...controls, body, footer],
      ),
    );
  }

  Widget _wideTable(BuildContext context, List<T> rows) {
    final sortIndex = widget.columns.indexWhere((c) => c.sortKey != null && c.sortKey == _sortBy);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: DataTable(
        showCheckboxColumn: false,
        sortColumnIndex: sortIndex < 0 ? null : sortIndex,
        sortAscending: _sortDir == 'asc',
        headingRowHeight: 42,
        dataRowMinHeight: 40,
        dataRowMaxHeight: 60,
        columnSpacing: 20,
        columns: [
          for (final c in widget.columns)
            DataColumn(
              label: Text(c.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              numeric: c.numeric,
              onSort: c.sortKey == null ? null : (_, _) => _sort(c.sortKey!),
            ),
          if (widget.rowActions != null) const DataColumn(label: SizedBox.shrink()),
        ],
        rows: [
          for (final row in rows)
            DataRow(
              selected: widget.isSelected?.call(row) ?? false,
              onSelectChanged: widget.onRowTap == null ? null : (_) => widget.onRowTap!(row),
              onLongPress: widget.onRowLongPress == null ? null : () => widget.onRowLongPress!(row),
              cells: [
                for (final c in widget.columns)
                  DataCell(
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: c.maxWidth),
                      child: c.cell?.call(context, row) ?? Text(c.text(row), overflow: TextOverflow.ellipsis, maxLines: 2),
                    ),
                  ),
                if (widget.rowActions != null) DataCell(widget.rowActions!(context, row)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _compactRow(BuildContext context, T row) {
    final cols = widget.columns;
    final title = widget.compactTitle?.call(row) ?? cols.first.text(row);
    final subtitle =
        widget.compactSubtitle?.call(row) ??
        cols.skip(1).take(cols.length > 3 ? 3 : cols.length - 1).map((c) => c.text(row)).where((s) => s.isNotEmpty && s != '—').join(' · ');
    final trailing =
        widget.compactTrailing?.call(context, row) ??
        (cols.length > 1 ? (cols.last.cell?.call(context, row) ?? Text(cols.last.text(row), style: const TextStyle(fontSize: 12))) : null);
    final selected = widget.isSelected?.call(row) ?? false;
    return Material(
      color: selected ? AppColors.primary.withValues(alpha: 0.15) : Colors.transparent,
      child: InkWell(
        onTap: widget.onRowTap == null ? null : () => widget.onRowTap!(row),
        onLongPress: widget.onRowLongPress == null ? null : () => widget.onRowLongPress!(row),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.colors.border)),
          ),
          child: Row(
            children: [
              if (widget.compactLeading != null) ...[widget.compactLeading!(context, row), const SizedBox(width: 10)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle,
                          style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing],
              if (widget.rowActions != null) widget.rowActions!(context, row),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footer(BuildContext context, PaginationMeta meta) {
    final start = meta.total == 0 ? 0 : (meta.page - 1) * meta.pageSize + 1;
    final end = (meta.page * meta.pageSize).clamp(0, meta.total);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text('$start–$end of ${meta.total}', style: TextStyle(fontSize: 12.5, color: context.colors.textMuted)),
          ),
          DropdownButton<int>(
            value: _pageSize,
            underline: const SizedBox.shrink(),
            isDense: true,
            items: [
              for (final s in const [10, 25, 50, 100])
                DropdownMenuItem(
                  value: s,
                  child: Text('$s / page', style: const TextStyle(fontSize: 12.5)),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _pageSize = v);
              _reload();
            },
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: meta.page > 1 && !_loading
                ? () {
                    _page = meta.page - 1;
                    _load();
                  }
                : null,
            icon: const Icon(LucideIcons.chevronLeft),
          ),
          Text('${meta.page}/${meta.totalPages == 0 ? 1 : meta.totalPages}', style: const TextStyle(fontSize: 12.5)),
          IconButton(
            tooltip: 'Next page',
            onPressed: meta.page < meta.totalPages && !_loading
                ? () {
                    _page = meta.page + 1;
                    _load();
                  }
                : null,
            icon: const Icon(LucideIcons.chevronRight),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.textMuted),
          ),
          if (onRetry != null) ...[const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('Try again'))],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- advanced sheet

class _AdvancedFiltersSheet extends StatefulWidget {
  const _AdvancedFiltersSheet({required this.fields, required this.values, required this.labels});

  final List<AdminFilterField> fields;
  final Map<String, String> values;
  final Map<String, String> labels;

  @override
  State<_AdvancedFiltersSheet> createState() => _AdvancedFiltersSheetState();
}

class _AdvancedFiltersSheetState extends State<_AdvancedFiltersSheet> {
  late final Map<String, String> _v = {...widget.values};
  late final Map<String, String> _l = {...widget.labels};
  final Map<String, TextEditingController> _text = {};

  TextEditingController _ctl(String key) => _text.putIfAbsent(key, () => TextEditingController(text: _v[key] ?? ''));

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(String key, String? value) => setState(() {
    if (value == null || value.isEmpty) {
      _v.remove(key);
    } else {
      _v[key] = value;
    }
  });

  Future<void> _pickDates(AdminFilterField f) async {
    final from = _v[f.key] == null ? null : DateTime.tryParse(_v[f.key]!);
    final to = _v[f.key2!] == null ? null : DateTime.tryParse(_v[f.key2!]!);
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: from != null && to != null ? DateTimeRange(start: from, end: to) : null,
    );
    if (range == null) return;
    final fmt = DateFormat('yyyy-MM-dd');
    _set(f.key, fmt.format(range.start));
    _set(f.key2!, fmt.format(range.end));
  }

  Widget _field(AdminFilterField f) {
    switch (f.kind) {
      case AdminFilterKind.choice:
        final selected = (_v[f.key] ?? '').split(',').where((s) => s.isNotEmpty).toSet();
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final o in f.options)
              FilterChip(
                label: Text(o.label),
                selected: selected.contains(o.value),
                onSelected: (on) {
                  if (f.multi) {
                    final next = {...selected};
                    on ? next.add(o.value) : next.remove(o.value);
                    _set(f.key, next.join(','));
                  } else {
                    _set(f.key, on ? o.value : null);
                  }
                },
              ),
          ],
        );
      case AdminFilterKind.boolean:
        return SegmentedButton<String>(
          segments: [
            const ButtonSegment(value: '', label: Text('Any')),
            ButtonSegment(value: 'true', label: Text(f.yes)),
            ButtonSegment(value: 'false', label: Text(f.no)),
          ],
          selected: {_v[f.key] ?? ''},
          onSelectionChanged: (s) => _set(f.key, s.first),
        );
      case AdminFilterKind.dateRange:
        final has = _v[f.key] != null || _v[f.key2!] != null;
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDates(f),
                icon: const Icon(LucideIcons.calendar, size: 16),
                label: Text(has ? '${_v[f.key] ?? '…'} → ${_v[f.key2!] ?? '…'}' : 'Pick dates'),
              ),
            ),
            if (has)
              IconButton(
                onPressed: () {
                  _set(f.key, null);
                  _set(f.key2!, null);
                },
                icon: const Icon(LucideIcons.x, size: 16),
              ),
          ],
        );
      case AdminFilterKind.numberRange:
        return Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ctl(f.key),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Min', isDense: true),
                onChanged: (v) => _set(f.key, v.trim()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _ctl(f.key2!),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Max', isDense: true),
                onChanged: (v) => _set(f.key2!, v.trim()),
              ),
            ),
          ],
        );
      case AdminFilterKind.text:
        return TextField(
          controller: _ctl(f.key),
          decoration: InputDecoration(hintText: f.label, isDense: true),
          onChanged: (v) => _set(f.key, v.trim()),
        );
      case AdminFilterKind.rider:
        final id = _v[f.key];
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final rider = await pickRider(context);
                  if (rider == null) return;
                  _l[f.key] = rider.name;
                  _set(f.key, rider.id);
                },
                icon: const Icon(LucideIcons.bike, size: 16),
                label: Text(id == null ? 'Any rider' : (_l[f.key] ?? 'Selected rider')),
              ),
            ),
            if (id != null)
              IconButton(
                onPressed: () {
                  _l.remove(f.key);
                  _set(f.key, null);
                },
                icon: const Icon(LucideIcons.x, size: 16),
              ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Advanced filters', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _v.clear();
                    _l.clear();
                    for (final c in _text.values) {
                      c.clear();
                    }
                  }),
                  child: const Text('Reset'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                for (final f in widget.fields) ...[
                  Text(
                    f.label,
                    style: TextStyle(fontWeight: FontWeight.w600, color: context.colors.textMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 6),
                  _field(f),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + MediaQuery.of(context).viewInsets.bottom),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    _v.removeWhere((_, v) => v.isEmpty);
                    Navigator.pop(context, (_v, _l));
                  },
                  child: const Text('Apply filters'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- rider picker

/// Searchable single-rider picker (bottom sheet).
Future<Rider?> pickRider(BuildContext context) {
  return showModalBottomSheet<Rider>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _RiderPickerSheet(multi: false),
  );
}

/// Multi-rider picker; returns the chosen riders (null = cancelled).
Future<List<Rider>?> pickRiders(BuildContext context, {List<String> initial = const []}) {
  return showModalBottomSheet<List<Rider>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RiderPickerSheet(multi: true, initial: initial),
  );
}

class _RiderPickerSheet extends ConsumerStatefulWidget {
  const _RiderPickerSheet({required this.multi, this.initial = const []});

  final bool multi;
  final List<String> initial;

  @override
  ConsumerState<_RiderPickerSheet> createState() => _RiderPickerSheetState();
}

class _RiderPickerSheetState extends ConsumerState<_RiderPickerSheet> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Rider> _riders = const [];
  final Map<String, Rider> _picked = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final page = await ref.read(ridersRepositoryProvider).query({
        'pageSize': 100,
        if (_q.text.trim().isNotEmpty) 'q': _q.text.trim(),
        'sortBy': 'name',
        'sortDir': 'asc',
      });
      if (!mounted) return;
      setState(() {
        _riders = page.data;
        for (final r in page.data) {
          if (widget.initial.contains(r.id) && !_picked.containsKey(r.id)) _picked[r.id] = r;
        }
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _q,
              decoration: const InputDecoration(hintText: 'Search riders', prefixIcon: Icon(LucideIcons.search, size: 18), isDense: true),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), _load);
              },
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              controller: scroll,
              children: [
                for (final r in _riders)
                  widget.multi
                      ? CheckboxListTile(
                          value: _picked.containsKey(r.id),
                          title: Text(r.name),
                          subtitle: Text('${r.phoneNumber} · ${vehicleTypeLabel(r.vehicleType)}'),
                          onChanged: (on) => setState(() => on == true ? _picked[r.id] = r : _picked.remove(r.id)),
                        )
                      : ListTile(
                          title: Text(r.name),
                          subtitle: Text('${r.phoneNumber} · ${vehicleTypeLabel(r.vehicleType)}'),
                          onTap: () => Navigator.pop(context, r),
                        ),
              ],
            ),
          ),
          if (widget.multi)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context, <Rider>[]), child: const Text('All riders')),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, _picked.values.toList()),
                      child: Text('Use ${_picked.length} selected'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small coloured status pill used across admin tables.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(
        label,
        style: TextStyle(color: c, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

Color statusColor(String? status) => switch (status) {
  'PENDING' || 'OPEN' || 'IN_REVIEW' || 'PROOF_SUBMITTED' => Colors.orange,
  'PAID' || 'APPROVED' || 'RESOLVED' || 'DELIVERED' || 'ACTIVE' || 'CLOSED' => AppColors.success,
  'FAILED' || 'REJECTED' || 'CANCELLED' || 'SUSPENDED' || 'FAILED_DELIVERY' || 'DELETED' => AppColors.danger,
  _ => Colors.blueGrey,
};
