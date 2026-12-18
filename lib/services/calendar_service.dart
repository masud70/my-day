import 'package:device_calendar/device_calendar.dart' as dc;
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';

/// Reads events from the calendars on the device. Google Calendar shows up
/// here once the Google account is added to the phone (Android does this by
/// default; on iPhone add it under Settings › Apps › Calendar › Accounts).
class CalendarService {
  final _plugin = dc.DeviceCalendarPlugin();

  Future<bool> hasPermission() async => (await _plugin.hasPermissions()).data == true;

  Future<bool> requestPermission() async {
    if (await hasPermission()) return true;
    return (await _plugin.requestPermissions()).data == true;
  }

  Future<List<CalendarInfo>> calendars() async {
    if (!await hasPermission()) return [];
    final res = await _plugin.retrieveCalendars();
    return (res.data ?? const <dc.Calendar>[])
        .where((c) => c.id != null)
        .map((c) => CalendarInfo(
              c.id!,
              c.name ?? 'Calendar',
              c.accountName ?? '',
              Color(c.color ?? 0xFF5B8DEF).withAlpha(0xFF),
            ))
        .toList();
  }

  /// Events overlapping [from]..[to], from the calendars in [only]
  /// (every calendar when [only] is empty), sorted by start time.
  Future<List<CalEvent>> events(DateTime from, DateTime to, {Set<String> only = const {}}) async {
    if (!await hasPermission()) return [];
    final cals = await calendars();
    final out = <CalEvent>[];
    for (final cal in cals) {
      if (only.isNotEmpty && !only.contains(cal.id)) continue;
      final res = await _plugin.retrieveEvents(
        cal.id,
        dc.RetrieveEventsParams(startDate: from, endDate: to),
      );
      for (final e in res.data ?? const <dc.Event>[]) {
        if (e.start == null) continue;
        final allDay = e.allDay ?? false;
        // All-day events keep their calendar date; timed events become this
        // phone's local time.
        DateTime local(DateTime t) => allDay
            ? DateTime(t.year, t.month, t.day)
            : DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch);
        final start = local(e.start!);
        out.add(CalEvent(
          title: (e.title == null || e.title!.trim().isEmpty) ? '(No title)' : e.title!.trim(),
          start: start,
          end: e.end == null ? start : local(e.end!),
          allDay: allDay,
          location: e.location,
          color: cal.color,
          calendarName: cal.name,
        ));
      }
    }
    out.sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.start.compareTo(b.start);
    });
    return out;
  }
}
