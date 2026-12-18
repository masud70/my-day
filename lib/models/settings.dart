import 'package:adhan/adhan.dart';

/// What happens at a prayer time.
enum AlarmMode {
  off('Off'),
  vibrate('Vibrate only'),
  sound('Sound only'),
  both('Sound and vibrate');

  final String label;
  const AlarmMode(this.label);

  bool get plays => this == AlarmMode.sound || this == AlarmMode.both;
  bool get vibrates => this == AlarmMode.vibrate || this == AlarmMode.both;
}

/// The five prayers that can have an alarm.
const alarmPrayers = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];

class AppSettings {
  final CalculationMethod method;
  final Madhab madhab;
  final int hijriOffset; // days, -2..2
  final bool fahrenheit;
  final bool use24h;

  /// Seconds on clocks and countdowns, in the app and the widget.
  final bool showSeconds;

  /// The Hijri date next to the Gregorian one.
  final bool showHijri;

  /// Days in the forecast: 7, 14 or 30. Past 16 days it is a long-range outlook.
  final int forecastDays;

  /// Calendar ids to show. Empty means every calendar on the device.
  final Set<String> calendarIds;

  /// How solid the Android widgets' background is, in percent (0-100).
  final int widgetOpacity;

  /// The widgets' background colour (0xAARRGGBB), or null for each design's own.
  final int? widgetColor;

  /// An alarm for each prayer, by name. Missing means off.
  final Map<String, AlarmMode> alarms;

  /// The alarm sound: the phone's alarm sound, or an adhan file the user chose.
  final bool adhanSound;

  /// The chosen adhan file's name, for display; null when none was chosen.
  final String? adhanName;

  AlarmMode alarmFor(String prayer) => alarms[prayer] ?? AlarmMode.off;

  const AppSettings({
    this.method = CalculationMethod.north_america,
    this.madhab = Madhab.shafi,
    this.hijriOffset = 0,
    this.fahrenheit = false,
    this.use24h = false,
    this.showSeconds = true,
    this.showHijri = false,
    this.forecastDays = 7,
    this.calendarIds = const {},
    this.widgetOpacity = 90,
    this.widgetColor,
    this.alarms = const {},
    this.adhanSound = false,
    this.adhanName,
  });

  AppSettings copyWith({
    CalculationMethod? method,
    Madhab? madhab,
    int? hijriOffset,
    bool? fahrenheit,
    bool? use24h,
    bool? showSeconds,
    bool? showHijri,
    int? forecastDays,
    Set<String>? calendarIds,
    int? widgetOpacity,
    int? Function()? widgetColor,
    Map<String, AlarmMode>? alarms,
    bool? adhanSound,
    String? Function()? adhanName,
  }) =>
      AppSettings(
        method: method ?? this.method,
        madhab: madhab ?? this.madhab,
        hijriOffset: hijriOffset ?? this.hijriOffset,
        fahrenheit: fahrenheit ?? this.fahrenheit,
        use24h: use24h ?? this.use24h,
        showSeconds: showSeconds ?? this.showSeconds,
        showHijri: showHijri ?? this.showHijri,
        forecastDays: forecastDays ?? this.forecastDays,
        calendarIds: calendarIds ?? this.calendarIds,
        widgetOpacity: widgetOpacity ?? this.widgetOpacity,
        widgetColor: widgetColor != null ? widgetColor() : this.widgetColor,
        alarms: alarms ?? this.alarms,
        adhanSound: adhanSound ?? this.adhanSound,
        adhanName: adhanName != null ? adhanName() : this.adhanName,
      );

  Map<String, dynamic> toJson() => {
        'method': method.name,
        'madhab': madhab.name,
        'hijriOffset': hijriOffset,
        'fahrenheit': fahrenheit,
        'use24h': use24h,
        'showSeconds': showSeconds,
        'showHijri': showHijri,
        'forecastDays': forecastDays,
        'calendarIds': calendarIds.toList(),
        'widgetOpacity': widgetOpacity,
        'widgetColor': widgetColor,
        'alarms': {for (final e in alarms.entries) e.key: e.value.name},
        'adhanSound': adhanSound,
        'adhanName': adhanName,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        method: CalculationMethod.values.firstWhere(
          (m) => m.name == j['method'],
          orElse: () => CalculationMethod.north_america,
        ),
        madhab: Madhab.values.firstWhere((m) => m.name == j['madhab'], orElse: () => Madhab.shafi),
        hijriOffset: j['hijriOffset'] as int? ?? 0,
        fahrenheit: j['fahrenheit'] as bool? ?? false,
        use24h: j['use24h'] as bool? ?? false,
        showSeconds: j['showSeconds'] as bool? ?? true,
        showHijri: j['showHijri'] as bool? ?? false,
        forecastDays: j['forecastDays'] as int? ?? 7,
        calendarIds: {...(j['calendarIds'] as List? ?? const []).cast<String>()},
        widgetOpacity: ((j['widgetOpacity'] as int?) ?? 90).clamp(0, 100),
        widgetColor: j['widgetColor'] as int?,
        alarms: {
          for (final e in ((j['alarms'] as Map?) ?? const {}).entries)
            e.key as String: AlarmMode.values.firstWhere((m) => m.name == e.value, orElse: () => AlarmMode.off),
        },
        adhanSound: j['adhanSound'] as bool? ?? false,
        adhanName: j['adhanName'] as String?,
      );
}

const forecastChoices = [7, 14, 30];

const methodLabels = <CalculationMethod, String>{
  CalculationMethod.north_america: 'ISNA (North America)',
  CalculationMethod.muslim_world_league: 'Muslim World League',
  CalculationMethod.karachi: 'University of Islamic Sciences, Karachi',
  CalculationMethod.egyptian: 'Egyptian General Authority',
  CalculationMethod.umm_al_qura: 'Umm al-Qura, Makkah',
  CalculationMethod.dubai: 'Dubai',
  CalculationMethod.qatar: 'Qatar',
  CalculationMethod.kuwait: 'Kuwait',
  CalculationMethod.moon_sighting_committee: 'Moonsighting Committee',
  CalculationMethod.singapore: 'Singapore',
  CalculationMethod.turkey: 'Turkey (Diyanet)',
  CalculationMethod.tehran: 'Tehran',
};
