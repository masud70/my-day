import 'package:adhan/adhan.dart';
import 'package:hijri/hijri_calendar.dart';

import '../models/models.dart';
import '../models/settings.dart';

/// Prayer times are calculated on the device, so they work offline.
class PrayerService {
  PrayerDay forDay(Place place, DateTime day, AppSettings s) {
    final params = s.method.getParameters()..madhab = s.madhab;
    final pt = PrayerTimes(
      Coordinates(place.lat, place.lng),
      DateComponents(day.year, day.month, day.day),
      params,
    );
    return PrayerDay(DateTime(day.year, day.month, day.day), [
      PrayerTime('Fajr', pt.fajr),
      PrayerTime('Sunrise', pt.sunrise, isPrayer: false),
      PrayerTime('Dhuhr', pt.dhuhr),
      PrayerTime('Asr', pt.asr),
      PrayerTime('Maghrib', pt.maghrib),
      PrayerTime('Isha', pt.isha),
    ]);
  }

  double qibla(Place place) => Qibla(Coordinates(place.lat, place.lng)).direction;
}

const _hijriMonths = [
  'Muharram', 'Safar', 'Rabi al-Awwal', 'Rabi al-Thani', 'Jumada al-Ula', 'Jumada al-Akhirah', //
  'Rajab', "Sha'ban", 'Ramadan', 'Shawwal', "Dhu al-Qa'dah", 'Dhu al-Hijjah',
];
const _hijriMonthsShort = [
  'Muharram', 'Safar', 'Rabi I', 'Rabi II', 'Jumada I', 'Jumada II', //
  'Rajab', "Sha'ban", 'Ramadan', 'Shawwal', "Dhul Qa'dah", 'Dhul Hijjah',
];

/// e.g. "27 Jumada al-Akhirah 1448". [offsetDays] lets people match their
/// local moon sighting.
String hijriLabel(DateTime day, int offsetDays, {bool short = false}) {
  final h = HijriCalendar.fromDate(day.add(Duration(days: offsetDays)));
  final month = (short ? _hijriMonthsShort : _hijriMonths)[h.hMonth - 1];
  return '${h.hDay} $month ${h.hYear}';
}
