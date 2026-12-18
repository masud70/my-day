import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/widget_pin.dart';
import '../services/widget_sync.dart';
import '../state/day_store.dart';
import '../theme.dart';

/// One home-screen widget design.
class WidgetDesign {
  final String name;
  final String size;
  final String description;

  /// Android provider class (MyDayWidgets.kt).
  final String androidClass;
  final String preview;

  const WidgetDesign(this.name, this.size, this.description, this.androidClass, this.preview);
}

const widgetDesigns = [
  WidgetDesign('Classic', '4 × 3', "Time and weather, prayer times and the week's events, all in one place.",
      'app.myday.my_day.MyDayWidget', 'classic'),
  WidgetDesign('Time & weather', '4 × 1', "Classic's top: the time and date with the weather.",
      'app.myday.my_day.TopWidget', 'top'),
  WidgetDesign('Prayers & events', '4 × 2', "Classic's lower half: prayer times and the week's events.",
      'app.myday.my_day.PlanWidget', 'plan'),
  WidgetDesign('Glance', '4 × 1', 'A slim band: time, date, the next prayer and the temperature.',
      'app.myday.my_day.GlanceWidget', 'glance'),
  WidgetDesign('Prayer', '4 × 2', 'The next prayer large, how far through the current one you are, and all five times.',
      'app.myday.my_day.PrayerWidget', 'prayer'),
  WidgetDesign('Agenda', '4 × 3', "The next 7 days of events, grouped by day, in a list that scrolls.",
      'app.myday.my_day.AgendaWidget', 'agenda'),
  WidgetDesign('Forecast', '4 × 2', 'The weather now and over the next six hours, with the next prayer.',
      'app.myday.my_day.ForecastWidget', 'forecast'),
  WidgetDesign('Square', '2 × 2', 'A small poster on a sunrise gradient: time, temperature and the next prayer.',
      'app.myday.my_day.SquareWidget', 'square'),
];

/// Shows the widget designs; each can be added to the home screen.
class WidgetGalleryScreen extends StatelessWidget {
  const WidgetGalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final s = store.settings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Text('Widget designs', style: theme.textTheme.headlineSmall),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            Platform.isAndroid
                ? 'Pick a design and tap Add, or touch and hold the home screen, tap Widgets and find My Day. '
                    'You can have several.'
                : 'Touch and hold the home screen, tap Edit › Add Widget, then choose My Day.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('Show seconds'),
              subtitle: const Text('On the clock'),
              value: s.showSeconds,
              onChanged: (v) => store.updateSettings(s.copyWith(showSeconds: v)),
            ),
          ),
          const SizedBox(height: 8),
          const _BackgroundCard(),
          const SizedBox(height: 12),
          for (final d in widgetDesigns) ...[
            _DesignCard(design: d),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _DesignCard extends StatelessWidget {
  final WidgetDesign design;

  const _DesignCard({required this.design});

  Future<void> _add(BuildContext context) async {
    final store = context.read<DayStore>();
    final messenger = ScaffoldMessenger.of(context);
    switch (await WidgetPin.state()) {
      case PinState.blocked:
        if (context.mounted) await _explainBlocked(context);
        return;
      case PinState.unsupported:
        messenger.showSnackBar(const SnackBar(
          content: Text('Touch and hold the home screen, tap Widgets, then choose My Day.'),
        ));
        return;
      case PinState.ok:
        break;
    }
    final before = await WidgetSync.placedCount(design.androidClass);
    if (!await WidgetPin.request(design.androidClass)) {
      messenger.showSnackBar(const SnackBar(content: Text('Your launcher could not add the widget.')));
      return;
    }
    // The launcher asks the person to confirm. Once the widget is there, push
    // the day's data so its redraws (prayer times, midnight) are scheduled.
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (await WidgetSync.placedCount(design.androidClass) > before) {
        await store.pushWidgets();
        messenger.showSnackBar(SnackBar(content: Text('${design.name} added to your home screen.')));
        return;
      }
    }
  }

  /// Once the person comes back from the permission screen, add the widget
  /// if it is now allowed.
  void _retryOnReturn(BuildContext context) {
    late final AppLifecycleListener listener;
    listener = AppLifecycleListener(onResume: () async {
      listener.dispose();
      if (await WidgetPin.state() == PinState.ok && context.mounted) await _add(context);
    });
  }

  Future<void> _explainBlocked(BuildContext outer) => showDialog<void>(
        context: outer,
        builder: (context) => AlertDialog(
          title: const Text('Allow My Day to add widgets'),
          content: const Text(
            'Your phone only lets apps add widgets once you allow it.\n\n'
            'On the next screen, tap Other permissions › Home screen shortcuts and choose Allow. '
            'Then come back here and the widget will be added.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _retryOnReturn(outer);
                WidgetPin.openPermissions();
              },
              child: const Text('Open permissions'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A picture of the design on a home-screen-like backdrop.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF5B6478), Color(0xFF2C3A5C)],
              ),
            ),
            child: Center(
              // Fill the width the way the widget would; tall designs are
              // capped so one card never takes the whole screen.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: Image.asset(
                  'assets/widgets/${design.preview}.webp',
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox(height: 60),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(design.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(design.size, style: theme.textTheme.labelSmall),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(design.description, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (Platform.isAndroid) ...[
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Brand.sunrise, foregroundColor: Brand.midnight),
                    onPressed: () => _add(context),
                    child: const Text('Add'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Background colours for the widgets; null keeps each design's own.
const widgetColors = <(String, int)>[
  ('Black', 0xFF000000),
  ('Charcoal', 0xFF2B2D31),
  ('Navy', 0xFF16213E),
  ('Blue', 0xFF1D4ED8),
  ('Teal', 0xFF0F766E),
  ('Green', 0xFF166534),
  ('Plum', 0xFF581C87),
  ('Maroon', 0xFF7F1D1D),
  ('Sunrise', 0xFFF5A524),
  ('Sand', 0xFFF3E7D3),
  ('Mist', 0xFFE5E7EB),
  ('White', 0xFFFFFFFF),
];

/// The widgets' background: a colour, and on Android how see-through it is.
class _BackgroundCard extends StatelessWidget {
  const _BackgroundCard();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final s = store.settings;
    final theme = Theme.of(context);
    final picked = s.widgetColor;
    final name = picked == null
        ? 'Each design\'s own'
        : widgetColors.firstWhere((c) => c.$2 == picked, orElse: () => ('Custom', picked)).$1;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Background colour', style: theme.textTheme.titleMedium)),
                Text(name, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'The text turns light or dark to suit the colour.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _Swatch(
                  label: "Each design's own colours",
                  selected: picked == null,
                  onTap: () => store.updateSettings(s.copyWith(widgetColor: () => null)),
                ),
                for (final (label, c) in widgetColors)
                  _Swatch(
                    label: label,
                    color: Color(c),
                    selected: picked == c,
                    onTap: () => store.updateSettings(s.copyWith(widgetColor: () => c)),
                  ),
              ],
            ),
            if (Platform.isAndroid) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Text('Background opacity', style: theme.textTheme.titleMedium)),
                  Text('${s.widgetOpacity}%', style: theme.textTheme.titleMedium),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Lower it to let your wallpaper show through the widgets.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              Slider(
                value: s.widgetOpacity.toDouble(),
                min: 0,
                max: 100,
                divisions: 20,
                label: '${s.widgetOpacity}%',
                onChanged: (v) => store.updateSettings(s.copyWith(widgetOpacity: v.round())),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A round colour choice; without [color] it stands for "each design's own".
class _Swatch extends StatelessWidget {
  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  const _Swatch({required this.label, this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color;
    final onColor = c == null
        ? theme.colorScheme.onSurface
        : (c.computeLuminance() > 0.21 ? const Color(0xFF16213E) : Colors.white);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c ?? theme.colorScheme.surfaceContainerHighest,
              border: Border.all(
                color: selected ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
            child: selected
                ? Icon(Icons.check, size: 20, color: onColor)
                : c == null
                    ? Icon(Icons.brightness_auto_outlined, size: 20, color: onColor)
                    : null,
          ),
        ),
      ),
    );
  }
}
