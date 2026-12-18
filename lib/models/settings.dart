import 'package:adhan/adhan.dart';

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
