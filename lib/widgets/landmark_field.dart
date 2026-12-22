import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import '../data/places_repository.dart';
import '../models/landmark.dart';
import '../models/place.dart';

/// What the landmark box holds: free text, plus [id] when the text came
/// from a listed landmark (send `landmarkId`), or null for a typed-in one
/// (send only `landmark`; the server records it as a suggestion).
class LandmarkValue {
  const LandmarkValue({required this.text, this.id});

  static const empty = LandmarkValue(text: '');

  final String text;
  final String? id;

  bool get isEmpty => text.trim().isEmpty;
}

/// Searchable landmark input (`GET /places/landmarks/search`). Searches the
/// selected place [nodeId] (any level) or, without one, around
/// [latitude]/[longitude]. With [leg], only landmarks offered for that leg
/// are suggested. Picking a result calls [onPicked] too, so the caller can
/// move the pin there.
class LandmarkField extends ConsumerStatefulWidget {
  const LandmarkField({
    super.key,
    required this.value,
    required this.onChanged,
    this.onPicked,
    this.leg,
    this.nodeId,
    this.latitude,
    this.longitude,
    this.isRequired = false,
    this.dense = false,
  });

  final LandmarkValue value;
  final ValueChanged<LandmarkValue> onChanged;
  final ValueChanged<Landmark>? onPicked;
  final LocationLeg? leg;
  final String? nodeId;
  final double? latitude;
  final double? longitude;
  final bool isRequired;

  /// Compact layout for map overlays (shorter suggestion list, no label).
  final bool dense;

  @override
  ConsumerState<LandmarkField> createState() => _LandmarkFieldState();
}

class _LandmarkFieldState extends ConsumerState<LandmarkField> {
  late final _controller = TextEditingController(text: widget.value.text);
  final _focus = FocusNode();
  Timer? _debounce;
  List<Landmark> _results = const [];
  bool _loading = false;
  bool _open = false;
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        setState(() => _open = true);
        _search(_controller.text);
      } else {
        // Delay so a tap on a suggestion lands before the list closes.
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted && !_focus.hasFocus) setState(() => _open = false);
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant LandmarkField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value.text != _controller.text && !_focus.hasFocus) {
      _controller.text = widget.value.text;
    }
    if (oldWidget.nodeId != widget.nodeId && _open) _search(_controller.text);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged(String text) {
    // Any edit detaches the text from a listed landmark.
    widget.onChanged(LandmarkValue(text: text));
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(text));
  }

  Future<void> _search(String text) async {
    final seq = ++_searchSeq;
    setState(() => _loading = true);
    try {
      final results = await ref
          .read(placesRepositoryProvider)
          .searchLandmarks(
            leg: widget.leg,
            nodeId: widget.nodeId,
            q: text,
            lat: widget.nodeId == null ? widget.latitude : null,
            lng: widget.nodeId == null ? widget.longitude : null,
            limit: 15,
          );
      if (!mounted || seq != _searchSeq) return;
      setState(() => _results = results);
    } catch (_) {
      if (mounted && seq == _searchSeq) setState(() => _results = const []);
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _loading = false);
    }
  }

  void _pick(Landmark landmark) {
    _controller.text = landmark.name;
    widget.onChanged(LandmarkValue(text: landmark.name, id: landmark.id));
    widget.onPicked?.call(landmark);
    _focus.unfocus();
    setState(() => _open = false);
  }

  void _useTyped() {
    widget.onChanged(LandmarkValue(text: _controller.text.trim()));
    _focus.unfocus();
    setState(() => _open = false);
  }

  void _clear() {
    _controller.clear();
    widget.onChanged(LandmarkValue.empty);
  }

  @override
  Widget build(BuildContext context) {
    final types = {
      for (final t in ref.watch(landmarkTypesProvider).valueOrNull ?? const <LandmarkType>[])
        t.type: t,
    };
    final typed = _controller.text.trim();
    final exact = _results.any((l) => l.name.toLowerCase() == typed.toLowerCase());
    final picked = widget.value.id != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.dense) ...[
          Text(
            widget.isRequired ? 'Nearest landmark' : 'Nearest landmark (optional)',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: _controller,
          focusNode: _focus,
          onChanged: _onTextChanged,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            isDense: widget.dense,
            hintText: widget.dense
                ? (widget.isRequired ? 'Nearest landmark' : 'Nearest landmark (optional)')
                : 'Search e.g. temple, chowk, school',
            prefixIcon: Icon(
              picked ? LucideIcons.badgeCheck : LucideIcons.landmark,
              size: 18,
              color: picked ? AppColors.success : null,
            ),
            suffixIcon: _loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : typed.isEmpty
                ? null
                : IconButton(
                    onPressed: _clear,
                    icon: const Icon(LucideIcons.x, size: 16),
                  ),
            filled: true,
            fillColor: context.colors.cardAlt,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (_open && (_results.isNotEmpty || (typed.isNotEmpty && !exact)))
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: BoxConstraints(maxHeight: widget.dense ? 180 : 260),
            decoration: BoxDecoration(
              color: context.colors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.border),
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final l in _results)
                  ListTile(
                    dense: true,
                    leading: Text(l.icon, style: const TextStyle(fontSize: 20)),
                    title: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [
                        l.displayType ?? types[l.type]?.label ?? l.type,
                        if (l.placePath != null && l.placePath!.isNotEmpty) l.placePath!,
                        if (l.distanceKm != null) '${l.distanceKm!.toStringAsFixed(1)} km',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onTap: () => _pick(l),
                  ),
                if (typed.isNotEmpty && !exact)
                  ListTile(
                    dense: true,
                    leading: const Icon(LucideIcons.plus, size: 18),
                    title: Text(
                      "Use '$typed' as new landmark",
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: _useTyped,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
