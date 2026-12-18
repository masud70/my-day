import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/settings.dart';
import '../services/prayer_service.dart';
import '../state/day_store.dart';
import '../theme.dart';
import '../ui/components.dart';

class PrayerScreen extends StatelessWidget {
  final VoidCallback onOpenSettings;

  const PrayerScreen({super.key, required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final theme = Theme.of(context);
    final d = store.data;
    final today = d?.today;
    final now = store.now;
    final use24h = store.settings.use24h;

    if (today == null || d?.place == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Prayer times need your location.', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: onOpenSettings, child: const Text('Set location')),
            ],
          ),
        ),
      );
    }

    final current = today.currentAt(now);
    final qibla = store.repo.prayers.qibla(d!.place!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        HeroPanel(
          padding: const EdgeInsets.all(24),
          child: Tick(
            seconds: store.settings.showSeconds,
            builder: (context, t) {
              final next = today.nextAt(t) ?? d.tomorrow?.prayers.first;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      DateFormat('EEEE, d MMMM').format(t),
                      if (store.settings.showHijri) hijriLabel(t, store.settings.hijriOffset),
                    ].join(' · '),
                    style: const TextStyle(color: Brand.nightMuted),
                  ),
                  const SizedBox(height: 14),
                  if (next != null) ...[
                    Text('Next: ${next.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        // A countdown in the last 30 minutes, otherwise the time.
                        inCountdown(next, t)
                            ? fmtCountdown(next.at.difference(t), seconds: store.settings.showSeconds)
                            : fmtTime(next.at, use24h),
                        style: theme.textTheme.displayMedium?.copyWith(
                          color: Brand.sunrise,
                          height: 1.05,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      inCountdown(next, t)
                          ? 'at ${fmtTime(next.at, use24h)}'
                          : next.at.day == t.day
                              ? 'Today'
                              : 'Tomorrow',
                      style: const TextStyle(color: Brand.nightMuted),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Today',
          padding: const EdgeInsets.fromLTRB(10, 18, 10, 10),
          child: Column(
            children: [
              for (final t in today.times)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: t.name == current?.name ? Brand.sunrise : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _icon(t.name),
                        size: 22,
                        color: t.name == current?.name
                            ? Brand.midnight
                            : t.isPrayer
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          t.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: t.isPrayer ? FontWeight.w600 : FontWeight.w400,
                            color: t.name == current?.name
                                ? Brand.midnight
                                : t.isPrayer
                                    ? null
                                    : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (t.name == current?.name)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: Text('Now', style: TextStyle(color: Brand.midnight, fontWeight: FontWeight.w600)),
                        ),
                      Text(
                        fmtTime(t.at, use24h),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: t.name == current?.name ? Brand.midnight : null,
                        ),
                      ),
                    ],
                  ),
                ),
              if (d.tomorrow != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Row(
                    children: [
                      Text('Tomorrow’s Fajr', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                      const Spacer(),
                      Text(fmtTime(d.tomorrow!.prayers.first.at, use24h),
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Qibla',
          child: Row(
            children: [
              _QiblaDial(bearing: qibla),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${qibla.toStringAsFixed(0)}° from north',
                        style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      'Face true north, then turn clockwise by this angle.',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Calculation',
          onTap: onOpenSettings,
          trailing: const Icon(Icons.chevron_right),
          child: Text(
            '${methodLabels[store.settings.method] ?? store.settings.method.name} · '
            'Asr: ${store.settings.madhab.name == 'hanafi' ? 'Hanafi' : 'Standard'}',
          ),
        ),
      ],
    );
  }

  IconData _icon(String name) => switch (name) {
        'Fajr' => Icons.dark_mode_outlined,
        'Sunrise' => Icons.wb_twilight,
        'Dhuhr' => Icons.light_mode_outlined,
        'Asr' => Icons.wb_sunny_outlined,
        'Maghrib' => Icons.nights_stay_outlined,
        _ => Icons.bedtime_outlined,
      };
}

class _QiblaDial extends StatelessWidget {
  final double bearing;

  const _QiblaDial({required this.bearing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox.square(
      dimension: 88,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.outlineVariant, width: 2),
            ),
          ),
          Positioned(
            top: 4,
            child: Text('N', style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          Transform.rotate(
            angle: bearing * math.pi / 180,
            child: const Icon(Icons.navigation, size: 40, color: Brand.sunrise),
          ),
        ],
      ),
    );
  }
}
