import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../models/settings.dart';
import 'weather_service.dart';

/// Settings, the last known place and the last weather forecast, kept on the
/// device so the app and the background refresh start from them.
class Storage {
  static const _settingsKey = 'settings';
  static const _placeKey = 'place';
  static const _weatherKey = 'weather';
  static const _eventsKey = 'events';

  Future<AppSettings> loadSettings() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_settingsKey);
    return s == null ? const AppSettings() : AppSettings.fromJson(jsonDecode(s));
  }

  Future<void> saveSettings(AppSettings s) async =>
      (await SharedPreferences.getInstance()).setString(_settingsKey, jsonEncode(s.toJson()));

  Future<Place?> loadPlace() async {
    final s = (await SharedPreferences.getInstance()).getString(_placeKey);
    return s == null ? null : Place.fromJson(jsonDecode(s));
  }

  Future<void> savePlace(Place p) async =>
      (await SharedPreferences.getInstance()).setString(_placeKey, jsonEncode(p.toJson()));

  Future<Weather?> loadWeather() async {
    final s = (await SharedPreferences.getInstance()).getString(_weatherKey);
    if (s == null) return null;
    try {
      return WeatherService.parse(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveWeather(Weather w) async =>
      (await SharedPreferences.getInstance()).setString(_weatherKey, jsonEncode(w.raw));

  /// The last events read from the phone's calendars, so the app can show
  /// them the moment it opens.
  Future<({bool allowed, List<CalEvent> events})?> loadEvents() async {
    final s = (await SharedPreferences.getInstance()).getString(_eventsKey);
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return (
        allowed: j['allowed'] as bool,
        events: [for (final e in j['events'] as List) CalEvent.fromJson(e as Map<String, dynamic>)],
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveEvents(bool allowed, List<CalEvent> events) async =>
      (await SharedPreferences.getInstance()).setString(
        _eventsKey,
        jsonEncode({'allowed': allowed, 'events': [for (final e in events) e.toJson()]}),
      );

  Future<void> clearWeather() async => (await SharedPreferences.getInstance()).remove(_weatherKey);
}
