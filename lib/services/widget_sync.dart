import 'dart:convert';
import 'dart:io';

import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../models/settings.dart';
import 'day_repository.dart';
import 'prayer_service.dart';
import 'weather_service.dart';

/// Sends the day's data to the home-screen widgets.
///
/// The widgets draw the clock and date themselves and work out the current
/// prayer from the saved times, so they stay right between app launches.
class WidgetSync {
  static const appGroup = 'group.app.myday.shared';
  static const iosKind = 'MyDayWidget';
  static const androidWidget = 'app.myday.my_day.MyDayWidget';

  /// Every Android widget design, by class (MyDayWidgets.kt).
  static const androidWidgets = [
    androidWidget,
    'app.myday.my_day.GlanceWidget',
    'app.myday.my_day.PrayerWidget',
    'app.myday.my_day.AgendaWidget',
    'app.myday.my_day.ForecastWidget',
    'app.myday.my_day.SquareWidget',
    'app.myday.my_day.TopWidget',
    'app.myday.my_day.PlanWidget',
  ];
  static const payloadKey = 'payload';

  static Future<void> init() async {
    if (Platform.isIOS) await HomeWidget.setAppGroupId(appGroup);
  }

  static String? _lastPushed;

  /// Saves the day for the widgets and redraws them. Skipped when nothing
  /// the widgets show has changed since the last push, unless [force].
  static Future<void> push(DayData d, AppSettings s, {bool force = false}) async {
    await init();
    final p = payload(d, s);
    final times = Platform.isIOS ? const <DateTime>[] : _updateTimes(d, s);
    final signature = jsonEncode({...p, 'updatedAt': null, 'times': times.map((t) => t.millisecondsSinceEpoch).toList()});
    if (!force && signature == _lastPushed) return;
    await HomeWidget.saveWidgetData<String>(payloadKey, jsonEncode(p));
    _lastPushed = signature;
    if (Platform.isIOS) {
      await HomeWidget.updateWidget(iOSName: iosKind);
      return;
    }
    // Only designs that are on the home screen need their redraws scheduled.
    final placed = {
      for (final w in await _installed()) ?w.androidClassName,
    };
    for (final name in androidWidgets) {
      try {
        await HomeWidget.updateWidget(qualifiedAndroidName: name);
        if (placed.contains(name)) {
          await HomeWidget.scheduleWidgetUpdates(times, qualifiedAndroidName: name);
        }
      } catch (_) {
        // The widget class is missing from the build: nothing to update.
      }
    }
  }

  /// How many widgets of one design are on the home screen.
  static Future<int> placedCount(String androidClass) async =>
      (await _installed()).where((w) => w.androidClassName == androidClass).length;

  static Future<List<HomeWidgetInfo>> _installed() async {
    try {
      return await HomeWidget.getInstalledWidgets();
    } catch (_) {
      return const [];
    }
  }

  /// Android redraws the widgets at each prayer time, at each of today's
  /// event starts and ends, and at midnight, so the highlight, the events
  /// list and the date move on without the app running.
  ///
  /// The next prayer counts down in its last 30 minutes, so there is also a
  /// redraw 30 minutes before each prayer (the countdown then ticks on its
  /// own). AM/PM is plain text on the widget, so it is redrawn at noon too.
  static List<DateTime> _updateTimes(DayData d, AppSettings s) {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final timed = d.eventsOn(now).where((e) => !e.allDay);
    final prayers = [...?d.today?.prayers, ...?d.tomorrow?.prayers];
    return {
      ...?d.today?.times.map((t) => t.at),
      ...?d.tomorrow?.times.map((t) => t.at),
      // The countdown ticks on its own, so one redraw when it starts.
      for (final p in prayers) p.at.subtract(const Duration(minutes: 30)),
      for (final e in timed) ...[e.start, e.end],
      midnight,
      midnight.add(const Duration(days: 1)),
      midnight.subtract(const Duration(hours: 12)), // noon today
      midnight.add(const Duration(hours: 12)), // noon tomorrow
    }.where((t) => t.isAfter(now)).toList()
      ..sort();
  }

  static Map<String, dynamic> payload(DayData d, AppSettings s) {
    final w = d.weather;
    final key = DateFormat('yyyy-MM-dd');
    Map<String, dynamic> day(PrayerDay pd) {
      final dw = w?.days.where((x) => key.format(x.date) == key.format(pd.date)).firstOrNull;
      return {
        'key': key.format(pd.date),
        'date': DateFormat('EEEE, d MMMM').format(pd.date),
        'dateShort': DateFormat('EEE, d MMM').format(pd.date),
        'hijri': hijriLabel(pd.date, s.hijriOffset),
        'hijriShort': hijriLabel(pd.date, s.hijriOffset, short: true),
        'hi': dw?.max.round(),
        'lo': dw?.min.round(),
        'sunrise': dw?.sunrise.millisecondsSinceEpoch,
        'sunset': dw?.sunset.millisecondsSinceEpoch,
        'prayers': [
          for (final t in pd.times) {'name': t.name, 'at': t.at.millisecondsSinceEpoch, 'prayer': t.isPrayer},
        ],
        'events': [
          for (final e in d.eventsOn(pd.date).take(40))
            {
              'title': e.title,
              'start': e.start.millisecondsSinceEpoch,
              'end': e.end.millisecondsSinceEpoch,
              'allDay': e.allDay,
              'color': _hex(e.color),
            },
        ],
      };
    }

    return {
      'v': 4,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
      'place': d.place?.name ?? 'Set location',
      'use24h': s.use24h,
      'showSeconds': s.showSeconds,
      'opacity': s.widgetOpacity,
      'bg': s.widgetColor == null ? null : '#${(s.widgetColor! & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
      'showHijri': s.showHijri,
      'unit': (w?.fahrenheit ?? s.fahrenheit) ? 'F' : 'C',
      'calendarAllowed': d.calendarAllowed,
      'weather': w == null
          ? null
          : {
              'temp': w.now.temp.round(),
              'feels': w.now.feelsLike.round(),
              'code': w.now.code,
              'isDay': w.now.isDay,
              'icon': weatherIconKey(w.now.code, isDay: w.now.isDay),
              'desc': weatherLabel(w.now.code),
            },
      // The coming week's events, each with the day it is listed under.
      'upcoming': [
        for (final g in d.upcoming(DateTime.now()))
          for (final e in g.events)
            {
              'day': key.format(g.day),
              'title': e.title,
              'start': e.start.millisecondsSinceEpoch,
              'end': e.end.millisecondsSinceEpoch,
              'allDay': e.allDay,
              'color': _hex(e.color),
            },
      ].take(60).toList(),
      // The coming hours, for the Forecast widget.
      'hours': [
        for (final h in (w?.hours ?? const <HourWeather>[])
            .where((h) => h.time.isAfter(DateTime.now().subtract(const Duration(hours: 1))))
            .take(12))
          {'at': h.time.millisecondsSinceEpoch, 'temp': h.temp.round(), 'icon': weatherIconKey(h.code, isDay: h.isDay)},
      ],
      'days': [
        if (d.today != null) day(d.today!),
        if (d.tomorrow != null) day(d.tomorrow!),
      ],
    };
  }

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
