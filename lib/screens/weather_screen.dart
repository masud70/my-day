import 'dart:math' as math;

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/weather_service.dart';
import '../state/day_store.dart';
import '../theme.dart';
import '../ui/components.dart';

class WeatherScreen extends StatelessWidget {
  const WeatherScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final theme = Theme.of(context);
    final w = store.data?.weather;
    final use24h = store.settings.use24h;

    if (w == null) {
      return _Empty(
        loading: store.weatherBusy || store.locating || store.refreshing,
        message: store.data?.place == null
            ? 'Set your location in Settings to see the weather.'
            : 'No forecast yet. Pull down to refresh.',
        onRefresh: store.refresh,
      );
    }

    final now = store.now;
    final hours = w.hours.where((h) => h.time.isAfter(now.subtract(const Duration(hours: 1)))).take(24).toList();
    final today = w.today;
    final weekMin = w.days.map((d) => d.min).reduce((a, b) => a < b ? a : b);
    final weekMax = w.days.map((d) => d.max).reduce((a, b) => a > b ? a : b);
    // Chance-of-rain blue, lighter in dark mode so it reads on navy.
    final rain = theme.brightness == Brightness.dark ? const Color(0xFF8AB4F8) : const Color(0xFF2F6BD0);

    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          HeroPanel(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(store.data?.place?.name ?? '', style: const TextStyle(color: Brand.nightMuted)),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: fmtTemp(w.now.temp)),
                          TextSpan(
                            text: w.fahrenheit ? 'F' : 'C',
                            style: theme.textTheme.headlineMedium?.copyWith(color: Brand.nightMuted),
                          ),
                        ]),
                        style: theme.textTheme.displayLarge?.copyWith(color: Brand.daylight, height: 1),
                      ),
                      const SizedBox(height: 6),
                      Text(weatherLabel(w.now.code),
                          style: const TextStyle(color: Brand.daylight, fontSize: 18, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('Feels like ${fmtTemp(w.now.feelsLike, unit: w.unit)}',
                          style: const TextStyle(color: Brand.daylight, fontWeight: FontWeight.w500)),
                      if (today != null)
                        Text(
                          'H ${fmtTemp(today.max)} · L ${fmtTemp(today.min)}',
                          style: const TextStyle(color: Brand.nightMuted),
                        ),
                    ],
                  ),
                ),
                Icon(weatherIcon(w.now.code, isDay: w.now.isDay), size: 72, color: Brand.sunrise),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Next 24 hours',
            padding: const EdgeInsets.fromLTRB(18, 18, 0, 12),
            child: _HourlyStrip(hours: hours, use24h: use24h, rain: rain),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: '${w.days.length}-day forecast',
            child: Column(
              children: [
                for (final (i, d) in w.days.indexed) ...[
                  if (d.outlook && (i == 0 || !w.days[i - 1].outlook))
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 6),
                      child: Row(
                        children: [
                          Text('LONG-RANGE OUTLOOK',
                              style: theme.textTheme.labelSmall?.copyWith(
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurfaceVariant,
                              )),
                          const SizedBox(width: 8),
                          Expanded(child: Divider(color: theme.colorScheme.outlineVariant)),
                        ],
                      ),
                    ),
                  _DayRow(
                    day: d,
                    label: i == 0
                        ? 'Today'
                        : DateFormat(w.days.length > 7 ? 'EEE d' : 'EEE').format(d.date),
                    lo: weekMin,
                    hi: weekMax,
                    rain: rain,
                  ),
                ],
                if (w.days.any((d) => d.outlook))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Days after the 16th are a long-range outlook and change more often.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                if (store.settings.forecastDays > w.days.length && !store.weatherBusy)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Only ${w.days.length} days are available for this place right now.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (today != null)
            StatGrid(tiles: [
              StatTile(icon: Icons.water_drop_outlined, label: 'Humidity', value: '${w.now.humidity}%'),
              StatTile(icon: Icons.air, label: 'Wind', value: '${w.now.wind.round()} ${w.windUnit}'),
              StatTile(icon: Icons.wb_twilight, label: 'Sunrise', value: fmtTime(today.sunrise, use24h)),
              StatTile(icon: Icons.nights_stay_outlined, label: 'Sunset', value: fmtTime(today.sunset, use24h)),
              StatTile(icon: Icons.umbrella_outlined, label: 'Chance of rain', value: '${today.precipChance}%'),
              StatTile(icon: Icons.light_mode_outlined, label: 'UV index', value: today.uv.toStringAsFixed(0)),
            ]),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Updated ${fmtTime(w.fetchedAt, use24h)} · Data from Open-Meteo',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// One day of the forecast: name, icon, rain chance, low, range bar, high.
class _DayRow extends StatelessWidget {
  final DayWeather day;
  final String label;
  final double lo, hi;
  final Color rain;

  const _DayRow({required this.day, required this.label, required this.lo, required this.hi, required this.rain});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Opacity(
      opacity: day.outlook ? 0.8 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 66,
              child: Text(label,
                  maxLines: 1, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            ),
            Icon(weatherIcon(day.code), size: 22),
            SizedBox(
              width: 44,
              child: Text(!day.outlook && day.precipChance >= 20 ? '${day.precipChance}%' : '',
                  textAlign: TextAlign.center, style: theme.textTheme.labelSmall?.copyWith(color: rain)),
            ),
            SizedBox(
              width: 40,
              child: Text(fmtTemp(day.min), textAlign: TextAlign.right, style: TextStyle(color: muted)),
            ),
            const SizedBox(width: 10),
            Expanded(child: _RangeBar(min: day.min, max: day.max, lo: lo, hi: hi)),
            const SizedBox(width: 10),
            SizedBox(
              width: 40,
              child: Text(fmtTemp(day.max), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The next 24 hours as columns: time, icon, a temperature curve with the
/// value on each point, and the chance of rain when there is any.
class _HourlyStrip extends StatelessWidget {
  final List<HourWeather> hours;
  final bool use24h;
  final Color rain;

  const _HourlyStrip({required this.hours, required this.use24h, required this.rain});

  static const _cell = 58.0;
  static const _curve = 54.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showRain = hours.any((h) => h.precipChance >= 10);
    final muted = theme.colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(right: 12),
      child: Stack(
        children: [
          // "Now" column background.
          Positioned(
            left: 2,
            top: 0,
            bottom: 0,
            width: _cell - 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Column(
            children: [
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (i, h) in hours.indexed)
                    SizedBox(
                      width: _cell,
                      child: Column(
                        children: [
                          Text(
                            i == 0 ? 'Now' : use24h ? DateFormat('HH:mm').format(h.time) : '${DateFormat('h').format(h.time)} ${amPm(h.time)}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500,
                              color: i == 0 ? theme.colorScheme.onSurface : muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Icon(
                            weatherIcon(h.code, isDay: h.isDay),
                            size: 24,
                            color: h.code <= 1 ? Brand.sunrise : theme.colorScheme.onSurface,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              CustomPaint(
                size: Size(_cell * hours.length, _curve + 22),
                painter: _TempCurve(
                  temps: [for (final h in hours) h.temp],
                  cell: _cell,
                  line: Brand.sunrise,
                  text: theme.textTheme.labelLarge!.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (showRain)
                Row(
                  children: [
                    for (final h in hours)
                      SizedBox(
                        width: _cell,
                        child: h.precipChance >= 10
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.water_drop, size: 11, color: rain),
                                  const SizedBox(width: 2),
                                  Text('${h.precipChance}%',
                                      style: theme.textTheme.labelSmall?.copyWith(color: rain)),
                                ],
                              )
                            : const SizedBox(height: 16),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
            ],
          ),
        ],
      ),
    );
  }
}

class _TempCurve extends CustomPainter {
  final List<double> temps;
  final double cell;
  final Color line;
  final TextStyle text;

  _TempCurve({required this.temps, required this.cell, required this.line, required this.text});

  @override
  void paint(Canvas canvas, Size size) {
    if (temps.isEmpty) return;
    final lo = temps.reduce(math.min), hi = temps.reduce(math.max);
    final span = (hi - lo).abs() < 0.5 ? 1.0 : hi - lo;
    const top = 22.0; // room for the label above the highest point
    final h = size.height - top - 6;
    final pts = [
      for (final (i, t) in temps.indexed) Offset(cell * i + cell / 2, top + (1 - (t - lo) / span) * h),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    // Soft fill under the curve, then the line.
    final fill = Path.from(path)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.22), line.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    for (final (i, p) in pts.indexed) {
      canvas.drawCircle(p, 3.2, Paint()..color = line);
      final tp = TextPainter(text: TextSpan(text: fmtTemp(temps[i]), style: text), textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy - tp.height - 5));
    }
  }

  @override
  bool shouldRepaint(covariant _TempCurve old) => old.temps != temps || old.text != text || old.line != line;
}

/// Where a day's low-to-high range sits within the week's range.
class _RangeBar extends StatelessWidget {
  final double min, max, lo, hi;

  const _RangeBar({required this.min, required this.max, required this.lo, required this.hi});

  @override
  Widget build(BuildContext context) {
    final span = (hi - lo).abs() < 0.1 ? 1.0 : hi - lo;
    final start = (min - lo) / span;
    final end = (max - lo) / span;
    return LayoutBuilder(builder: (context, c) {
      return Container(
        height: 6,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Stack(children: [
          Positioned(
            left: c.maxWidth * start,
            width: (c.maxWidth * (end - start)).clamp(6, c.maxWidth),
            top: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(color: Brand.sunrise, borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ]),
      );
    });
  }
}

class _Empty extends StatelessWidget {
  final bool loading;
  final String message;
  final Future<void> Function() onRefresh;

  const _Empty({required this.loading, required this.message, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 80),
          Center(
            child: loading
                ? const CircularProgressIndicator()
                : Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
