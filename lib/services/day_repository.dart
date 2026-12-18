import '../models/models.dart';
import '../models/settings.dart';
import 'calendar_service.dart';
import 'location_service.dart';
import 'prayer_service.dart';
import 'storage.dart';
import 'weather_service.dart';

/// Everything the home tab and the widget need about one day.
class DayData {
  final Place? place;
  final Weather? weather;
  final PrayerDay? today;
  final PrayerDay? tomorrow;

  /// Events from the start of today through the next [upcomingDays] days.
  final List<CalEvent> events;
  final bool calendarAllowed;
  final DateTime builtAt;

  const DayData({
    required this.place,
    required this.weather,
    required this.today,
    required this.tomorrow,
    required this.events,
    required this.calendarAllowed,
    required this.builtAt,
  });

  List<CalEvent> eventsOn(DateTime day) => events.where((e) => e.occursOn(day)).toList();

  /// Events still to come, from now to the end of the [upcomingDays]th day
  /// (today included), grouped by day. Each event is listed once: on the
  /// day it starts, or today if it is already under way.
  List<({DateTime day, List<CalEvent> events})> upcoming(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(today.year, today.month, today.day + upcomingDays);
    final byDay = <DateTime, List<CalEvent>>{};
    for (final e in events) {
      // All-day events end at midnight after their last day.
      final over = e.allDay
          ? (e.end.isAfter(e.start) ? !e.end.isAfter(today) : e.start.isBefore(today))
          : !e.end.isAfter(now);
      if (over) continue;
      final starts = DateTime(e.start.year, e.start.month, e.start.day);
      final day = starts.isBefore(today) ? today : starts;
      if (!day.isBefore(end)) continue;
      (byDay[day] ??= []).add(e);
    }
    final days = byDay.keys.toList()..sort();
    return [for (final d in days) (day: d, events: byDay[d]!)];
  }
}

/// How many days of events the app and widgets show, today included.
const upcomingDays = 7;

/// Gets each kind of data on its own schedule; the app keeps the last of
/// each on the device so it can open instantly with what it knew.
///
/// - **Place:** saved; GPS is checked now and then, and the place's name is
///   looked up again only after moving more than [movedKm].
/// - **Weather:** saved forecast, fetched again when it is too old or the
///   place, unit or forecast length changed.
/// - **Events:** read from the phone's calendars (fast, no network), saved.
/// - **Prayer times:** calculated on the phone once per day, place and method.
class DayRepository {
  final storage = Storage();
  final location = LocationService();
  final weatherService = WeatherService();
  final prayers = PrayerService();
  final calendar = CalendarService();

  /// Moves shorter than this keep the saved place (and its prayer times and
  /// forecast) as they are.
  static const movedKm = 1.0;

  /// Where the phone is now. Returns [saved] untouched when it was set by
  /// hand, when GPS is unavailable, or when the phone hasn't moved
  /// [movedKm]; otherwise a new, named, saved place.
  Future<Place?> locate(Place? saved, {bool ask = false, bool rename = false}) async {
    if (saved != null && saved.manual) return saved;
    final fix = await location.position(ask: ask);
    if (fix == null) return saved;
    if (saved != null &&
        !rename &&
        LocationService.distanceKm(saved.lat, saved.lng, fix.lat, fix.lng) < movedKm) {
      return saved;
    }
    final place = Place(lat: fix.lat, lng: fix.lng, name: await location.nameFor(fix.lat, fix.lng));
    await storage.savePlace(place);
    return place;
  }

  /// Whether [w] is still right for [place] and the settings, and younger
  /// than [maxAge].
  static bool weatherIsFresh(Weather w, Place place, AppSettings s, Duration maxAge) {
    final lat = (w.raw['_lat'] as num?)?.toDouble() ?? place.lat;
    final lng = (w.raw['_lng'] as num?)?.toDouble() ?? place.lng;
    return w.fahrenheit == s.fahrenheit &&
        (w.raw['_days'] as int? ?? 7) == s.forecastDays &&
        LocationService.distanceKm(lat, lng, place.lat, place.lng) < movedKm &&
        DateTime.now().difference(w.fetchedAt) < maxAge;
  }

  /// [cached] if it is fresh enough, otherwise a new forecast (saved). When
  /// the network fails, [cached] is kept.
  Future<Weather?> weather(Place place, AppSettings s, Weather? cached, {required Duration maxAge}) async {
    if (cached != null && weatherIsFresh(cached, place, s, maxAge)) return cached;
    try {
      final w = await weatherService.fetch(
        place,
        fahrenheit: s.fahrenheit,
        days: s.forecastDays,
        previous: cached?.raw,
      );
      await storage.saveWeather(w);
      return w;
    } catch (_) {
      return cached;
    }
  }

  /// The coming week's events from the phone's calendars (saved too).
  Future<({bool allowed, List<CalEvent> events})> events(AppSettings s) async {
    final allowed = await calendar.hasPermission();
    var events = <CalEvent>[];
    if (allowed) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      events = await calendar.events(
        today,
        DateTime(today.year, today.month, today.day + upcomingDays),
        only: s.calendarIds,
      );
    }
    await storage.saveEvents(allowed, events);
    return (allowed: allowed, events: events);
  }

  final _prayerMemo = <String, PrayerDay>{};

  /// Prayer times for one day, worked out once per day, place and method.
  PrayerDay prayerDay(Place place, DateTime day, AppSettings s) {
    final key = '${day.year}-${day.month}-${day.day} '
        '${place.lat.toStringAsFixed(3)},${place.lng.toStringAsFixed(3)} ${s.method.name} ${s.madhab.name}';
    if (_prayerMemo.length > 8) _prayerMemo.clear();
    return _prayerMemo[key] ??= prayers.forDay(place, day, s);
  }

  DayData compose({
    required AppSettings settings,
    required Place? place,
    required Weather? weather,
    required List<CalEvent> events,
    required bool calendarAllowed,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    return DayData(
      place: place,
      weather: weather,
      today: place == null ? null : prayerDay(place, today, settings),
      tomorrow: place == null ? null : prayerDay(place, tomorrow, settings),
      events: events,
      calendarAllowed: calendarAllowed,
      builtAt: now,
    );
  }

  /// Everything at once, from the saved place. Used by the background task.
  Future<DayData> load({
    required AppSettings settings,
    Duration maxWeatherAge = const Duration(minutes: 15),
  }) async {
    final place = await storage.loadPlace();
    var weather = await storage.loadWeather();
    if (place != null) weather = await this.weather(place, settings, weather, maxAge: maxWeatherAge);
    var ev = await storage.loadEvents() ?? (allowed: false, events: const <CalEvent>[]);
    try {
      ev = await events(settings);
    } catch (_) {}
    return compose(
      settings: settings,
      place: place,
      weather: weather,
      events: ev.events,
      calendarAllowed: ev.allowed,
    );
  }
}
