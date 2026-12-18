import 'dart:io';

import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/day_repository.dart';
import '../services/prayer_service.dart';
import '../services/weather_service.dart';
import '../services/widget_sync.dart';
import '../state/day_store.dart';
import '../theme.dart';
import '../ui/components.dart';

enum AppTab { home, weather, prayer, calendar, settings }

const _tabular = [FontFeature.tabularFigures()];

class HomeScreen extends StatelessWidget {
  final void Function(AppTab tab) onOpen;

  const HomeScreen({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final theme = Theme.of(context);
    final s = store.settings;
    final d = store.data;
    final now = store.now;
    final use24h = s.use24h;
    final w = d?.weather;
    final today = d?.today;
    final todayWeather = w?.today;
    final sunrise = today?.times.where((t) => t.name == 'Sunrise').firstOrNull?.at ?? todayWeather?.sunrise;

    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Row(
            children: [
              const LogoMark(size: 30),
              const SizedBox(width: 10),
              Text('My Day', style: theme.textTheme.titleLarge),
              const Spacer(),
              const RefreshButton(),
              const SizedBox(width: 2),
              ActionChip(
                avatar: const Icon(Icons.place_outlined, size: 18),
                label: Text(d?.place?.name.split(',').first ?? 'Set location'),
                onPressed: () => onOpen(AppTab.settings),
              ),
            ],
          ),
          if (store.error != null) ...[
            const SizedBox(height: 12),
            Text(store.error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),

          // Time, date and weather.
          HeroPanel(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tick(
                        seconds: s.showSeconds,
                        builder: (context, t) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                fmtClock(t, use24h),
                                style: theme.textTheme.displayMedium?.copyWith(
                                  color: Brand.daylight,
                                  height: 1,
                                  fontFeatures: _tabular,
                                ),
                              ),
                              if (s.showSeconds)
                                Text(
                                  DateFormat(':ss').format(t),
                                  style: theme.textTheme.headlineSmall?.copyWith(
                                    color: Brand.nightMuted,
                                    fontFeatures: _tabular,
                                  ),
                                ),
                              if (!use24h) ...[
                                const SizedBox(width: 6),
                                Text(DateFormat('a').format(t),
                                    style: const TextStyle(color: Brand.nightMuted, fontWeight: FontWeight.w600)),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // One line: shrinks a little rather than wrapping.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(DateFormat('EEEE, d MMMM').format(now),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      ),
                      if (s.showHijri) ...[
                        const SizedBox(height: 2),
                        Text(hijriLabel(now, s.hijriOffset), style: const TextStyle(color: Brand.nightMuted)),
                      ],
                    ],
                  ),
                ),
                if (w != null) ...[
                  const SizedBox(width: 12),
                  InkWell(
                    onTap: () => onOpen(AppTab.weather),
                    borderRadius: BorderRadius.circular(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(weatherIcon(w.now.code, isDay: w.now.isDay), color: Brand.sunrise, size: 26),
                            const SizedBox(width: 6),
                            Text(fmtTemp(w.now.temp, unit: w.unit),
                                style: theme.textTheme.headlineMedium?.copyWith(color: Brand.daylight)),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text('Feels like ${fmtTemp(w.now.feelsLike, unit: w.unit)}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        // Capped so a long condition never squeezes the clock.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            [
                              weatherLabel(w.now.code),
                              if (todayWeather != null) 'H ${fmtTemp(todayWeather.max)} L ${fmtTemp(todayWeather.min)}',
                            ].join(' · '),
                            textAlign: TextAlign.end,
                            style: const TextStyle(color: Brand.nightMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (today != null) ...[
            SectionCard(
              title: 'Prayer times',
              onTap: () => onOpen(AppTab.prayer),
              trailing: Tick(
                seconds: s.showSeconds,
                builder: (context, t) {
                  final next = today.nextAt(t) ?? d?.tomorrow?.prayers.first;
                  if (next == null) return const SizedBox.shrink();
                  return Text(
                    nextPrayerLabel(next, t, use24h: use24h, seconds: s.showSeconds),
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontFeatures: _tabular),
                  );
                },
              ),
              child: PrayerStrip(day: today, now: now, use24h: use24h),
            ),
            const SizedBox(height: 14),
          ],

          _EventsCard(data: d, now: now, use24h: use24h, onOpen: () => onOpen(AppTab.calendar)),
          const SizedBox(height: 14),

          if (todayWeather != null)
            StatGrid(tiles: [
              StatTile(icon: Icons.wb_twilight, label: 'Sunrise', value: fmtTime(sunrise!, use24h)),
              StatTile(icon: Icons.nights_stay_outlined, label: 'Sunset', value: fmtTime(todayWeather.sunset, use24h)),
              StatTile(icon: Icons.umbrella_outlined, label: 'Chance of rain', value: '${todayWeather.precipChance}%'),
              StatTile(icon: Icons.light_mode_outlined, label: 'UV index', value: todayWeather.uv.toStringAsFixed(0)),
            ]),
          const _WidgetTip(),
          if (w != null) ...[
            const SizedBox(height: 16),
            Center(
              child: Text(
                'Weather updated ${fmtTime(w.fetchedAt, use24h)}',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Today's events still to come, all of them. When there are none, says so
/// and gives a look at tomorrow.
class _EventsCard extends StatelessWidget {
  final DayData? data;
  final DateTime now;
  final bool use24h;
  final VoidCallback onOpen;

  const _EventsCard({required this.data, required this.now, required this.use24h, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final store = context.read<DayStore>();
    final d = data;
    final all = d?.eventsOn(now) ?? <CalEvent>[];
    final events = all.where((e) => e.allDay || e.end.isAfter(now)).toList();

    final Widget child;
    if (d != null && !d.calendarAllowed) {
      child = _EmptyEvents(
        icon: Icons.event_available_outlined,
        title: 'See your events here',
        subtitle: 'Allow calendar access to show Google and other calendars on this phone.',
        action: FilledButton.tonal(onPressed: store.connectCalendar, child: const Text('Allow calendar access')),
      );
    } else if (events.isEmpty) {
      child = _EmptyEvents(
        icon: Icons.event_available_outlined,
        title: all.isEmpty ? 'No events today' : 'No more events today',
        subtitle: d == null ? '' : tomorrowSummary(d, now, use24h),
      );
    } else {
      child = Column(children: [for (final e in events) EventRow(event: e, use24h: use24h, now: now)]);
    }

    return SectionCard(
      title: events.isEmpty ? 'Today' : 'Today · ${events.length} ${events.length == 1 ? 'event' : 'events'}',
      trailing: Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
      onTap: onOpen,
      child: child,
    );
  }
}

/// E.g. "Tomorrow: 3 events, first at 8:30 AM".
String tomorrowSummary(DayData d, DateTime now, bool use24h) {
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final events = d.eventsOn(tomorrow);
  if (events.isEmpty) return 'Nothing on tomorrow either.';
  final timed = events.where((e) => !e.allDay).toList();
  final count = '${events.length} ${events.length == 1 ? 'event' : 'events'}';
  if (timed.isEmpty) return 'Tomorrow: $count, all day.';
  return 'Tomorrow: $count, first at ${fmtTime(timed.first.start, use24h)}.';
}

class _EmptyEvents extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  const _EmptyEvents({required this.icon, required this.title, required this.subtitle, this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: Brand.sunrise),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ],
              if (action != null) ...[const SizedBox(height: 10), action!],
            ],
          ),
        ),
      ],
    );
  }
}

/// Offers to add the widget, and hides once one is on the home screen.
class _WidgetTip extends StatefulWidget {
  const _WidgetTip();

  @override
  State<_WidgetTip> createState() => _WidgetTipState();
}

class _WidgetTipState extends State<_WidgetTip> with WidgetsBindingObserver {
  bool _installed = true; // hidden until we know

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    try {
      final installed = (await HomeWidget.getInstalledWidgets()).isNotEmpty;
      if (mounted) setState(() => _installed = installed);
    } catch (_) {
      if (mounted) setState(() => _installed = false);
    }
  }

  Future<void> _add() async {
    if (await HomeWidget.isRequestPinWidgetSupported() == true) {
      await HomeWidget.requestPinWidget(qualifiedAndroidName: WidgetSync.androidWidget);
      await Future<void>.delayed(const Duration(seconds: 3));
      await _check();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Touch and hold the home screen, tap Widgets, then choose My Day.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_installed) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SectionCard(
        title: 'Home-screen widget',
        child: Row(
          children: [
            const LogoMark(size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                Platform.isAndroid
                    ? 'Keep your day on the home screen.'
                    : 'Touch and hold the home screen, tap Edit › Add Widget, then choose My Day.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            if (Platform.isAndroid) ...[
              const SizedBox(width: 10),
              FilledButton(onPressed: _add, child: const Text('Add')),
            ],
          ],
        ),
      ),
    );
  }
}
