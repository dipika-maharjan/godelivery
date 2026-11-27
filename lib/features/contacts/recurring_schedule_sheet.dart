import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/contacts_repository.dart';
import '../../models/contact.dart';
import 'contact_utils.dart';

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Create a recurring shipment from a past order ([fromOrderId]) or edit an
/// existing schedule ([existing]). Returns the saved schedule.
Future<RecurringOrder?> showRecurringScheduleSheet(
  BuildContext context, {
  String? fromOrderId,
  String? defaultName,
  RecurringOrder? existing,
}) {
  return showModalBottomSheet<RecurringOrder>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RecurringScheduleSheet(fromOrderId: fromOrderId, defaultName: defaultName, existing: existing),
  );
}

class _RecurringScheduleSheet extends ConsumerStatefulWidget {
  const _RecurringScheduleSheet({this.fromOrderId, this.defaultName, this.existing});

  final String? fromOrderId;
  final String? defaultName;
  final RecurringOrder? existing;

  @override
  ConsumerState<_RecurringScheduleSheet> createState() => _RecurringScheduleSheetState();
}

class _RecurringScheduleSheetState extends ConsumerState<_RecurringScheduleSheet> {
  late final _name = TextEditingController(text: widget.existing?.name ?? widget.defaultName ?? '');
  late RecurringFrequency _frequency = widget.existing?.frequency ?? RecurringFrequency.weekly;
  late int _interval = widget.existing?.interval ?? 1;
  late final Set<int> _weekdays = {...?widget.existing?.weekdays, if (widget.existing == null) DateTime.now().weekday % 7};
  late int _dayOfMonth = widget.existing?.dayOfMonth ?? DateTime.now().day.clamp(1, 28);
  late TimeOfDay _time = () {
    final parts = (widget.existing?.timeOfDay ?? '09:00').split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }();
  late DateTime _start = widget.existing == null ? DateTime.now() : DateTime.parse(widget.existing!.startDate);
  late DateTime? _end = widget.existing?.endDate == null ? null : DateTime.parse(widget.existing!.endDate!);
  late final _maxRuns = TextEditingController(text: widget.existing?.maxRuns?.toString() ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _maxRuns.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return showSnack(context, 'Give the schedule a name.');
    if (_frequency == RecurringFrequency.weekly && _weekdays.isEmpty) return showSnack(context, 'Pick at least one day.');
    setState(() => _saving = true);
    final repo = ref.read(contactsRepositoryProvider);
    final time = '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
    final body = repo.scheduleBody(
      name: _name.text.trim(),
      frequency: _frequency,
      interval: _interval,
      weekdays: _frequency == RecurringFrequency.weekly ? (_weekdays.toList()..sort()) : const [],
      dayOfMonth: _frequency == RecurringFrequency.monthly ? _dayOfMonth : null,
      timeOfDay: time,
      startDate: _ymd(_start),
      endDate: _end == null ? null : _ymd(_end!),
      maxRuns: int.tryParse(_maxRuns.text.trim()),
    );
    try {
      final saved = widget.existing == null
          ? await repo.createRecurring({...body, 'fromOrderId': widget.fromOrderId})
          : await repo.updateRecurring(widget.existing!.id, {...body, if (_end == null) 'clearEndDate': true});
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e, 'Could not save the schedule.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<DateTime?> _date(DateTime initial, {DateTime? first}) => showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first ?? DateTime.now().subtract(const Duration(days: 1)),
    lastDate: DateTime.now().add(const Duration(days: 730)),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'Repeat this shipment' : 'Edit schedule',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              const Text(
                'Same packages, pickup and receiver. A saved contact\'s latest address is used. Nepal time.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 16),
              SegmentedButton<RecurringFrequency>(
                segments: const [
                  ButtonSegment(value: RecurringFrequency.daily, label: Text('Daily')),
                  ButtonSegment(value: RecurringFrequency.weekly, label: Text('Weekly')),
                  ButtonSegment(value: RecurringFrequency.monthly, label: Text('Monthly')),
                ],
                selected: {_frequency},
                onSelectionChanged: (s) => setState(() => _frequency = s.first),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Every'),
                  IconButton(
                    onPressed: _interval > 1 ? () => setState(() => _interval--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$_interval', style: const TextStyle(fontWeight: FontWeight.w700)),
                  IconButton(
                    onPressed: _interval < 12 ? () => setState(() => _interval++) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                  Text(switch (_frequency) {
                    RecurringFrequency.daily => _interval > 1 ? 'days' : 'day',
                    RecurringFrequency.weekly => _interval > 1 ? 'weeks' : 'week',
                    RecurringFrequency.monthly => _interval > 1 ? 'months' : 'month',
                  }),
                ],
              ),
              if (_frequency == RecurringFrequency.weekly)
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < 7; i++)
                      FilterChip(
                        label: Text(weekdayShort[i]),
                        selected: _weekdays.contains(i),
                        onSelected: (v) => setState(() => v ? _weekdays.add(i) : _weekdays.remove(i)),
                      ),
                  ],
                ),
              if (_frequency == RecurringFrequency.monthly)
                DropdownButtonFormField<int>(
                  initialValue: _dayOfMonth,
                  decoration: const InputDecoration(labelText: 'Day of month'),
                  items: [for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('$d'))],
                  onChanged: (v) => setState(() => _dayOfMonth = v ?? 1),
                ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Time'),
                trailing: Text(_time.format(context)),
                onTap: () async {
                  final t = await showTimePicker(context: context, initialTime: _time);
                  if (t != null) setState(() => _time = t);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Starts'),
                trailing: Text(shortDate.format(_start)),
                onTap: () async {
                  final d = await _date(_start);
                  if (d != null) setState(() => _start = d);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ends'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_end == null ? 'Never' : shortDate.format(_end!)),
                    if (_end != null)
                      IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () => setState(() => _end = null)),
                  ],
                ),
                onTap: () async {
                  final d = await _date(_end ?? _start, first: _start);
                  if (d != null) setState(() => _end = d);
                },
              ),
              TextField(
                controller: _maxRuns,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Stop after (orders, optional)'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : widget.existing == null ? 'Schedule' : 'Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
