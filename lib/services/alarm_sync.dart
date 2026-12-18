import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../models/models.dart';
import '../models/settings.dart';
import 'prayer_service.dart';

/// Prayer alarms (Android only for now).
///
/// The app works out the alarm times for the next week and saves them where
/// the Android side reads them (PrayerAlarms.kt), then asks it to set the next
/// one. Each alarm sets the one after it when it rings, and the background
/// task keeps the week topped up, so alarms ring with the app closed.
class AlarmSync {
  static const days = 7;

  /// Saved with home_widget, so the background task can write it too.
  static const key = 'alarms';

  /// Receives "set the next alarm" (home_widget's update broadcast).
  static const receiver = 'app.myday.my_day.PrayerAlarmReceiver';

  static const _channel = MethodChannel('app.myday/alarms');
  static String? _last;

  static bool get supported => Platform.isAndroid;

  /// The alarms from [now] for [days] days, in order.
  static List<Map<String, dynamic>> plan(Place place, AppSettings s, DateTime now, {PrayerService? prayers}) {
    final service = prayers ?? PrayerService();
    final today = DateTime(now.year, now.month, now.day);
    return [
      for (var i = 0; i <= days; i++)
        for (final t in service.forDay(place, DateTime(today.year, today.month, today.day + i), s).prayers)
          if (s.alarmFor(t.name) != AlarmMode.off && t.at.isAfter(now))
            {
              'at': t.at.millisecondsSinceEpoch,
              'name': t.name,
              'sound': s.alarmFor(t.name).plays,
              'vibrate': s.alarmFor(t.name).vibrates,
            },
    ];
  }

  /// Saves the alarms and has Android set the next one. Skipped when nothing
  /// changed since the last call.
  static Future<void> sync(Place? place, AppSettings s, {PrayerService? prayers}) async {
    if (!supported) return;
    final items = place == null ? const <Map<String, dynamic>>[] : plan(place, s, DateTime.now(), prayers: prayers);
    final json = jsonEncode({'adhan': s.adhanSound, 'items': items});
    if (json == _last) return;
    await HomeWidget.saveWidgetData<String>(key, json);
    await HomeWidget.updateWidget(qualifiedAndroidName: receiver);
    _last = json;
  }

  /// Whether the app may show notifications (always true before Android 13).
  static Future<bool> notificationsAllowed() async =>
      await _channel.invokeMethod<bool>('notificationsAllowed') ?? true;

  /// Asks for the notification permission; true when granted.
  static Future<bool> requestNotifications() async =>
      await _channel.invokeMethod<bool>('requestNotifications') ?? false;

  /// Lets the user pick an audio file and keeps a copy for the alarms.
  /// Returns the file's name, or null when nothing was picked.
  static Future<String?> pickAdhan() => _channel.invokeMethod<String>('pickAdhan');

  /// Plays the alarm sound now, as a test; [adhan] picks the chosen file.
  static Future<void> preview({required bool adhan}) =>
      _channel.invokeMethod('preview', {'adhan': adhan});

  /// Stops a test or a ringing alarm.
  static Future<void> stop() => _channel.invokeMethod('stop');
}
