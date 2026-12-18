import 'dart:async';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/day_store.dart';
import '../theme.dart';

/// "Today", "Tomorrow", or e.g. "Sat 19 Dec".
String dayLabel(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(day.year, day.month, day.day);
  final diff = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  return DateFormat('EEE d MMM').format(d);
}

String fmtTime(DateTime t, bool use24h) => DateFormat(use24h ? 'HH:mm' : 'h:mm a').format(t);

/// Clock time without the AM/PM part, for large displays.
String fmtClock(DateTime t, bool use24h, {bool seconds = false}) =>
    DateFormat('${use24h ? 'HH:mm' : 'h:mm'}${seconds ? ':ss' : ''}').format(t);

/// Time left, e.g. "11h 31m" or, with seconds, "11h 31m 05s".
String fmtCountdown(Duration d, {bool seconds = false}) {
  if (d.isNegative) d = Duration.zero;
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  String two(int n) => n.toString().padLeft(2, '0');
  if (seconds) {
    if (h > 0) return '${h}h ${two(m)}m ${two(s)}s';
    if (m > 0) return '${m}m ${two(s)}s';
    return '${s}s';
  }
  // Without seconds, round up so "0m" never shows before the time.
  final up = Duration(minutes: (d.inSeconds / 60).ceil());
  final uh = up.inHours;
  final um = up.inMinutes.remainder(60);
  if (uh == 0) return '${math.max(um, 1)}m';
  return '${uh}h ${um}m';
}

/// The next prayer counts down only in its last 30 minutes.
const countdownWindow = Duration(minutes: 30);

bool inCountdown(PrayerTime next, DateTime now) => next.at.difference(now) <= countdownWindow;

/// "Fajr in 12m 05s" in the last 30 minutes, otherwise "Fajr at 7:42 AM".
String nextPrayerLabel(PrayerTime next, DateTime now, {required bool use24h, required bool seconds}) =>
    inCountdown(next, now)
        ? '${next.name} in ${fmtCountdown(next.at.difference(now), seconds: seconds)}'
        : '${next.name} at ${fmtTime(next.at, use24h)}';

/// A temperature, e.g. "-11°", or "-11°C" when [unit] is given.
String fmtTemp(double t, {String unit = '°'}) => '${t.round()}$unit';

/// Rebuilds [builder] every second (or every minute when [seconds] is off),
/// so only the clock repaints, not the whole page.
class Tick extends StatefulWidget {
  final bool seconds;
  final Widget Function(BuildContext context, DateTime now) builder;

  const Tick({super.key, required this.seconds, required this.builder});

  @override
  State<Tick> createState() => _TickState();
}

class _TickState extends State<Tick> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(Tick old) {
    super.didUpdateWidget(old);
    if (old.seconds != widget.seconds) _schedule();
  }

  /// Wake at the start of the next second (or minute), so the display
  /// changes in step with the phone's clock.
  void _schedule() {
    _timer?.cancel();
    final now = DateTime.now();
    final wait = widget.seconds
        ? Duration(milliseconds: 1000 - now.millisecond)
        : Duration(seconds: 60 - now.second, milliseconds: -now.millisecond);
    _timer = Timer(wait, () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// The brand's midnight panel at the top of a page. In dark mode it gets a
/// lighter gradient and an outline, so it stands out from the background.
class HeroPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const HeroPanel({super.key, required this.child, this.padding = const EdgeInsets.all(22)});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF2A3A68), Color(0xFF1B2748)]
              : const [Color(0xFF223159), Brand.midnight],
        ),
        border: dark ? Border.all(color: const Color(0xFF3A4C78)) : null,
      ),
      child: DefaultTextStyle.merge(style: const TextStyle(color: Brand.daylight), child: child),
    );
  }
}

IconData weatherIcon(int code, {bool isDay = true}) {
  if (code <= 1) return isDay ? Icons.wb_sunny_outlined : Icons.nightlight_outlined;
  if (code == 2) return isDay ? Icons.wb_cloudy_outlined : Icons.cloud_outlined;
  if (code == 3) return Icons.cloud_outlined;
  if (code == 45 || code == 48) return Icons.foggy;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) return Icons.ac_unit;
  if (code >= 95) return Icons.thunderstorm_outlined;
  return Icons.water_drop_outlined;
}

/// A titled card. Tapping it runs [onTap].
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title!.toUpperCase(),
                        style: theme.textTheme.labelMedium?.copyWith(
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 14),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Five prayers in a row, the current one highlighted in Sunrise amber.
class PrayerStrip extends StatelessWidget {
  final PrayerDay day;
  final DateTime now;
  final bool use24h;

  const PrayerStrip({super.key, required this.day, required this.now, required this.use24h});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = day.currentAt(now);
    return Row(
      children: [
        for (final p in day.prayers)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: p.name == current?.name ? Brand.sunrise : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(
                    p.name,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: p.name == current?.name ? Brand.midnight : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // "7:42" with a smaller "AM" after it; shrinks to fit.
                  FittedBox(
                    child: Text.rich(
                      TextSpan(
                        text: DateFormat(use24h ? 'HH:mm' : 'h:mm').format(p.at),
                        children: [
                          if (!use24h)
                            TextSpan(
                              text: ' ${DateFormat('a').format(p.at)}',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: p.name == current?.name ? Brand.midnight : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class EventRow extends StatelessWidget {
  final CalEvent event;
  final bool use24h;
  final bool showDate;

  /// When given, an event under way is marked "Now".
  final DateTime? now;

  const EventRow({super.key, required this.event, required this.use24h, this.showDate = false, this.now});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = now;
    final live = n != null && !event.allDay && !event.start.isAfter(n) && event.end.isAfter(n);
    final when = event.allDay
        ? 'All day'
        : live
            ? 'Now · until ${fmtTime(event.end, use24h)}'
            : '${fmtTime(event.start, use24h)} – ${fmtTime(event.end, use24h)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 5, right: 12),
            decoration: BoxDecoration(color: event.color, shape: BoxShape.circle),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (showDate) DateFormat('EEE d MMM').format(event.start),
                    when,
                    if (event.location != null && event.location!.trim().isNotEmpty) event.location!.trim(),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: live ? Brand.sunrise : theme.colorScheme.onSurfaceVariant,
                    fontWeight: live ? FontWeight.w600 : null,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A small labelled figure, e.g. "Sunset · 4:29 PM".
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const StatTile({super.key, required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-column grid of [StatTile]s.
class StatGrid extends StatelessWidget {
  final List<StatTile> tiles;

  const StatGrid({super.key, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < tiles.length ? 10 : 0),
            child: Row(
              children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: 10),
                Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
              ],
            ),
          ),
      ],
    );
  }
}

/// The My Day "Calendar Sun" logo mark.
class LogoMark extends StatelessWidget {
  final double size;

  const LogoMark({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: size, child: CustomPaint(painter: _LogoPainter()));
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.scale(s);
    final bg = Paint()..color = Brand.midnight;
    final page = Paint()..color = Brand.daylight;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(22.5)), bg);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(22, 30, 56, 48), const Radius.circular(9)), page);
    final ring = Paint()
      ..color = Brand.midnight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final x in [33.0, 61.0]) {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, 23, 6, 14), const Radius.circular(3));
      canvas.drawRRect(r, page);
      canvas.drawRRect(r, ring);
    }
    final sun = Path()
      ..moveTo(37, 65)
      ..arcToPoint(const Offset(63, 65), radius: const Radius.circular(13))
      ..close();
    canvas.drawPath(sun, Paint()..color = Brand.sunrise);
    canvas.drawLine(
      const Offset(31, 65),
      const Offset(69, 65),
      Paint()
        ..color = Brand.midnight
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Refreshes location, weather and events now. Shows a spinner meanwhile.
class RefreshButton extends StatelessWidget {
  const RefreshButton({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    return IconButton(
      tooltip: 'Refresh',
      onPressed: store.refreshing ? null : store.refresh,
      icon: store.refreshing
          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.refresh),
    );
  }
}
