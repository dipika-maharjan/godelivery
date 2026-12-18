import 'package:intl/intl.dart';

/// Nepal is UTC+05:45 all year (no daylight saving).
const _nepalOffset = Duration(hours: 5, minutes: 45);

/// [value] shifted to Nepal wall-clock time, whatever the device zone is.
DateTime toNepalTime(DateTime value) => value.toUtc().add(_nepalOffset);

final _dateTime = DateFormat('d MMM y, h:mm a');
final _date = DateFormat('d MMM y');
final _time = DateFormat('h:mm a');

/// "12 Dec 2026, 3:42 PM" in Nepal time; [fallback] when [value] is null.
/// Use for createdAt and every other timestamp shown to users.
String formatDateTime(DateTime? value, {String fallback = '—'}) =>
    value == null ? fallback : _dateTime.format(toNepalTime(value));

/// "12 Dec 2026" in Nepal time. Only for calendar dates (scheduled day,
/// date of birth…), never for timestamps such as createdAt.
String formatDateOnly(DateTime? value, {String fallback = '—'}) =>
    value == null ? fallback : _date.format(toNepalTime(value));

/// "3:42 PM" in Nepal time.
String formatTimeOnly(DateTime? value, {String fallback = '—'}) =>
    value == null ? fallback : _time.format(toNepalTime(value));

/// Parses an ISO string and formats it with [formatDateTime].
String formatIsoDateTime(String? iso, {String fallback = '—'}) =>
    formatDateTime(iso == null ? null : DateTime.tryParse(iso), fallback: fallback);

/// "just now", "5 min ago", "3 h ago", "2 d ago", else [formatDateTime].
String formatRelative(DateTime? value, {String fallback = '—'}) {
  if (value == null) return fallback;
  final diff = DateTime.now().difference(value);
  if (diff.isNegative) return formatDateTime(value);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return formatDateTime(value);
}
