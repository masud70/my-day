import 'package:material_ui/material_ui.dart';

/// A named location on Earth.
class Place {
  final double lat;
  final double lng;
  final String name;
  final bool manual;

  const Place({required this.lat, required this.lng, required this.name, this.manual = false});

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'name': name, 'manual': manual};

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        name: j['name'] as String,
        manual: j['manual'] as bool? ?? false,
      );
}

class WeatherNow {
  final double temp;
  final double feelsLike;
  final int code;
  final bool isDay;
  final double wind;
  final int humidity;

  const WeatherNow({
    required this.temp,
    required this.feelsLike,
    required this.code,
    required this.isDay,
    required this.wind,
    required this.humidity,
  });
}

class HourWeather {
  final DateTime time;
  final double temp;
  final int code;
  final int precipChance;
  final bool isDay;

  const HourWeather(this.time, this.temp, this.code, this.precipChance, this.isDay);
}

class DayWeather {
  final DateTime date;
  final int code;
  final double max;
  final double min;
  final DateTime sunrise;
  final DateTime sunset;
  final int precipChance;
  final double uv;

  /// A long-range outlook day (after day 16): less certain, and without
  /// sunrise, sunset, rain chance or UV.
  final bool outlook;

  const DayWeather({
    required this.date,
    required this.code,
    required this.max,
    required this.min,
    required this.sunrise,
    required this.sunset,
    required this.precipChance,
    required this.uv,
    this.outlook = false,
  });
}

class Weather {
  final WeatherNow now;
  final List<HourWeather> hours;
  final List<DayWeather> days;
  final DateTime fetchedAt;
  final bool fahrenheit;

  /// The raw API response, kept so the forecast can be cached and re-parsed.
  final Map<String, dynamic> raw;

  const Weather({
    required this.now,
    required this.hours,
    required this.days,
    required this.fetchedAt,
    required this.fahrenheit,
    required this.raw,
  });

  DayWeather? get today => days.isEmpty ? null : days.first;
  String get unit => fahrenheit ? '°F' : '°C';
  String get windUnit => fahrenheit ? 'mph' : 'km/h';
}

class PrayerTime {
  final String name;
  final DateTime at;

  /// Sunrise is listed with the prayers but is not itself a prayer.
  final bool isPrayer;

  const PrayerTime(this.name, this.at, {this.isPrayer = true});
}

class PrayerDay {
  final DateTime date;
  final List<PrayerTime> times; // Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha

  const PrayerDay(this.date, this.times);

  List<PrayerTime> get prayers => times.where((t) => t.isPrayer).toList();

  /// The prayer whose time has started and not yet ended, or null between
  /// sunrise and Dhuhr, and before Fajr.
  PrayerTime? currentAt(DateTime now) {
    PrayerTime? last;
    for (final t in times) {
      if (!t.at.isAfter(now)) last = t;
    }
    if (last == null || !last.isPrayer) return null;
    return last;
  }

  PrayerTime? nextAt(DateTime now) {
    for (final t in prayers) {
      if (t.at.isAfter(now)) return t;
    }
    return null;
  }
}

class CalEvent {
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;
  final Color color;
  final String calendarName;

  const CalEvent({
    required this.title,
    required this.start,
    required this.end,
    required this.allDay,
    required this.color,
    required this.calendarName,
    this.location,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'start': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
        'allDay': allDay,
        'location': location,
        'color': color.toARGB32(),
        'calendar': calendarName,
      };

  factory CalEvent.fromJson(Map<String, dynamic> j) => CalEvent(
        title: j['title'] as String,
        start: DateTime.fromMillisecondsSinceEpoch(j['start'] as int),
        end: DateTime.fromMillisecondsSinceEpoch(j['end'] as int),
        allDay: j['allDay'] as bool,
        location: j['location'] as String?,
        color: Color(j['color'] as int),
        calendarName: j['calendar'] as String,
      );

  bool occursOn(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    return start.isBefore(dayEnd) && end.isAfter(dayStart) ||
        (start.isAtSameMomentAs(end) && !start.isBefore(dayStart) && start.isBefore(dayEnd));
  }
}

class CalendarInfo {
  final String id;
  final String name;
  final String account;
  final Color color;

  const CalendarInfo(this.id, this.name, this.account, this.color);
}
