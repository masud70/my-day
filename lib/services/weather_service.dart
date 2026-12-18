import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// Weather from Open-Meteo (free, no API key).
///
/// The forecast covers up to 16 days. For longer, days 17 onwards come from
/// Open-Meteo's long-range outlook (ECMWF's 46-day model), which changes
/// slowly, so it is fetched at most every 6 hours.
class WeatherService {
  static const forecastMaxDays = 16;
  static const _outlookMaxAge = Duration(hours: 6);

  /// [previous] is the last saved response; its outlook is reused while fresh.
  Future<Weather> fetch(
    Place place, {
    required bool fahrenheit,
    int days = 7,
    Map<String, dynamic>? previous,
  }) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': place.lat.toStringAsFixed(4),
      'longitude': place.lng.toStringAsFixed(4),
      'current': 'temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,relative_humidity_2m',
      'hourly': 'temperature_2m,weather_code,precipitation_probability,is_day',
      'daily':
          'weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max,uv_index_max',
      'timezone': 'auto',
      'forecast_days': '${days.clamp(1, forecastMaxDays)}',
      'temperature_unit': fahrenheit ? 'fahrenheit' : 'celsius',
      'wind_speed_unit': fahrenheit ? 'mph' : 'kmh',
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('Weather service returned ${res.statusCode}');
    }
    final raw = jsonDecode(res.body) as Map<String, dynamic>;
    raw['_fetchedAt'] = DateTime.now().millisecondsSinceEpoch;
    raw['_fahrenheit'] = fahrenheit;
    raw['_days'] = days;
    raw['_lat'] = place.lat; // which place this forecast is for
    raw['_lng'] = place.lng;

    if (days > forecastMaxDays) {
      final old = previous?['_outlook'] as Map<String, dynamic>?;
      final oldAt = DateTime.fromMillisecondsSinceEpoch(old?['_fetchedAt'] as int? ?? 0);
      final reuse = old != null &&
          previous?['_fahrenheit'] == fahrenheit &&
          (old['_days'] as int? ?? 0) >= days &&
          DateTime.now().difference(oldAt) < _outlookMaxAge &&
          (old['_lat'] as num?)?.toStringAsFixed(1) == place.lat.toStringAsFixed(1) &&
          (old['_lng'] as num?)?.toStringAsFixed(1) == place.lng.toStringAsFixed(1);
      try {
        raw['_outlook'] = reuse ? old : await _fetchOutlook(place, fahrenheit: fahrenheit, days: days);
      } catch (_) {
        // The outlook is a bonus: without it the forecast stops at 16 days.
        if (old != null) raw['_outlook'] = old;
      }
    }
    return parse(raw);
  }

  Future<Map<String, dynamic>> _fetchOutlook(Place place, {required bool fahrenheit, required int days}) async {
    final uri = Uri.https('seasonal-api.open-meteo.com', '/v1/seasonal', {
      'latitude': place.lat.toStringAsFixed(4),
      'longitude': place.lng.toStringAsFixed(4),
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min',
      'models': 'ecmwf_ec46',
      'timezone': 'auto',
      'forecast_days': '$days',
      'temperature_unit': fahrenheit ? 'fahrenheit' : 'celsius',
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('Outlook service returned ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final daily = body['daily'] as Map<String, dynamic>;
    // Keep only the main run; the ensemble members are not shown.
    return {
      'daily': {
        for (final k in ['time', 'weather_code', 'temperature_2m_max', 'temperature_2m_min']) k: daily[k],
      },
      '_fetchedAt': DateTime.now().millisecondsSinceEpoch,
      '_days': days,
      '_lat': place.lat,
      '_lng': place.lng,
    };
  }

  static Weather parse(Map<String, dynamic> raw) {
    final c = raw['current'] as Map<String, dynamic>;
    final h = raw['hourly'] as Map<String, dynamic>;
    final d = raw['daily'] as Map<String, dynamic>;
    // Open-Meteo gives wall-clock times at the location (timezone=auto) plus
    // the location's UTC offset. Turn them into exact moments, so they are
    // right even if the phone's time zone data disagrees with the service's.
    final offset = Duration(seconds: (raw['utc_offset_seconds'] as num?)?.toInt() ?? 0);
    DateTime t(dynamic s) => DateTime.parse('${s as String}Z').subtract(offset).toLocal();
    double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
    int i(dynamic v) => (v as num?)?.round() ?? 0;

    final hourTimes = (h['time'] as List);
    final hours = <HourWeather>[
      for (var k = 0; k < hourTimes.length; k++)
        HourWeather(
          t(hourTimes[k]),
          n(h['temperature_2m'][k]),
          i(h['weather_code'][k]),
          i(h['precipitation_probability'][k]),
          i(h['is_day'][k]) == 1,
        ),
    ];
    final dayTimes = (d['time'] as List);
    final days = <DayWeather>[
      for (var k = 0; k < dayTimes.length; k++)
        DayWeather(
          date: DateTime.parse(dayTimes[k] as String), // a calendar date, not a moment
          code: i(d['weather_code'][k]),
          max: n(d['temperature_2m_max'][k]),
          min: n(d['temperature_2m_min'][k]),
          sunrise: t(d['sunrise'][k]),
          sunset: t(d['sunset'][k]),
          precipChance: i(d['precipitation_probability_max'][k]),
          uv: n(d['uv_index_max'][k]),
        ),
    ];

    // Long-range outlook after the last forecast day, up to the chosen length.
    final want = raw['_days'] as int? ?? days.length;
    final o = (raw['_outlook'] as Map<String, dynamic>?)?['daily'] as Map<String, dynamic>?;
    if (o != null && days.isNotEmpty) {
      final times = o['time'] as List;
      for (var k = 0; k < times.length && days.length < want; k++) {
        final date = DateTime.parse(times[k] as String);
        if (!date.isAfter(days.last.date)) continue;
        if (o['temperature_2m_max'][k] == null || o['temperature_2m_min'][k] == null) continue;
        days.add(DayWeather(
          date: date,
          code: i(o['weather_code'][k]),
          max: n(o['temperature_2m_max'][k]),
          min: n(o['temperature_2m_min'][k]),
          sunrise: date,
          sunset: date,
          precipChance: 0,
          uv: 0,
          outlook: true,
        ));
      }
    }

    return Weather(
      now: WeatherNow(
        temp: n(c['temperature_2m']),
        feelsLike: n(c['apparent_temperature']),
        code: i(c['weather_code']),
        isDay: i(c['is_day']) == 1,
        wind: n(c['wind_speed_10m']),
        humidity: i(c['relative_humidity_2m']),
      ),
      hours: hours,
      days: days,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(raw['_fetchedAt'] as int? ?? 0),
      fahrenheit: raw['_fahrenheit'] as bool? ?? false,
      raw: raw,
    );
  }
}

/// WMO weather codes, as used by Open-Meteo.
String weatherLabel(int code) {
  if (code == 0) return 'Clear';
  if (code == 1) return 'Mostly clear';
  if (code == 2) return 'Partly cloudy';
  if (code == 3) return 'Cloudy';
  if (code == 45 || code == 48) return 'Fog';
  if (code >= 51 && code <= 57) return 'Drizzle';
  if (code >= 61 && code <= 67) return 'Rain';
  if (code >= 71 && code <= 77) return 'Snow';
  if (code >= 80 && code <= 82) return 'Showers';
  if (code == 85 || code == 86) return 'Snow showers';
  if (code >= 95) return 'Thunderstorm';
  return 'Unknown';
}

/// Short icon key shared with the native widgets.
String weatherIconKey(int code, {bool isDay = true}) {
  if (code <= 1) return isDay ? 'sun' : 'moon';
  if (code <= 3) return 'cloud';
  if (code == 45 || code == 48) return 'fog';
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) return 'snow';
  if (code >= 95) return 'storm';
  return 'rain';
}
