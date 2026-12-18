import 'dart:async';

import 'package:adhan/adhan.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../models/settings.dart';
import '../services/location_service.dart';
import '../state/day_store.dart';
import 'widget_gallery_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final s = store.settings;
    final theme = Theme.of(context);
    final place = store.data?.place;

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          letterSpacing: 1.1,
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        header('Location'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(place?.name ?? 'Not set'),
                subtitle: Text(
                  place == null
                      ? 'Needed for weather and prayer times'
                      : place.manual
                      ? 'Chosen by hand'
                      : 'From GPS',
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.my_location),
                title: const Text('Use my current location'),
                onTap: store.useCurrentLocation,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.search),
                title: const Text('Choose a city'),
                onTap: () async {
                  final p = await showDialog<Place>(
                    context: context,
                    builder: (_) => const _CitySearchDialog(),
                  );
                  if (p != null) await store.setPlace(p);
                },
              ),
            ],
          ),
        ),

        header('Prayer times'),
        Card(
          child: Column(
            children: [
              ListTile(
                title: const Text('Calculation method'),
                subtitle: Text(methodLabels[s.method] ?? s.method.name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final m = await showModalBottomSheet<CalculationMethod>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => ListView(
                      shrinkWrap: true,
                      children: [
                        for (final e in methodLabels.entries)
                          ListTile(
                            title: Text(e.value),
                            trailing: e.key == s.method
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(context, e.key),
                          ),
                      ],
                    ),
                  );
                  if (m != null) {
                    await store.updateSettings(s.copyWith(method: m));
                  }
                },
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Asr time'),
                    const SizedBox(height: 10),
                    SegmentedButton<Madhab>(
                      segments: const [
                        ButtonSegment(
                          value: Madhab.shafi,
                          label: Text('Standard'),
                          tooltip: 'Shafi‘i, Maliki and Hanbali',
                        ),
                        ButtonSegment(
                          value: Madhab.hanafi,
                          label: Text('Hanafi'),
                          tooltip: 'Later Asr time',
                        ),
                      ],
                      showSelectedIcon: false,
                      selected: {s.madhab},
                      onSelectionChanged: (v) =>
                          store.updateSettings(s.copyWith(madhab: v.first)),
                    ),
                  ],
                ),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Show Hijri date'),
                value: s.showHijri,
                onChanged: (v) =>
                    store.updateSettings(s.copyWith(showHijri: v)),
              ),
              if (s.showHijri) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Hijri date adjustment')),
                      IconButton(
                        tooltip: 'One day earlier',
                        onPressed: s.hijriOffset > -2
                            ? () => store.updateSettings(
                                s.copyWith(hijriOffset: s.hijriOffset - 1),
                              )
                            : null,
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 52,
                        child: Text(
                          s.hijriOffset == 0
                              ? '0 days'
                              : '${s.hijriOffset > 0 ? '+' : ''}${s.hijriOffset}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: 'One day later',
                        onPressed: s.hijriOffset < 2
                            ? () => store.updateSettings(
                                s.copyWith(hijriOffset: s.hijriOffset + 1),
                              )
                            : null,
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        header('Display'),
        Card(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    const Expanded(child: Text('Temperature')),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('°C')),
                        ButtonSegment(value: true, label: Text('°F')),
                      ],
                      showSelectedIcon: false,
                      selected: {s.fahrenheit},
                      onSelectionChanged: (v) =>
                          store.updateSettings(s.copyWith(fahrenheit: v.first)),
                    ),
                  ],
                ),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('24-hour time'),
                value: s.use24h,
                onChanged: (v) => store.updateSettings(s.copyWith(use24h: v)),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Show seconds'),
                subtitle: const Text(
                  'On clocks and countdowns, here and in the widget',
                ),
                value: s.showSeconds,
                onChanged: (v) =>
                    store.updateSettings(s.copyWith(showSeconds: v)),
              ),
            ],
          ),
        ),

                header('Weather'),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Forecast length'),
                const SizedBox(height: 4),
                Text(
                  'Up to 16 days is a full forecast; 30 days adds a long-range outlook.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                SegmentedButton<int>(
                  segments: [
                    for (final n in forecastChoices) ButtonSegment(value: n, label: Text('$n days')),
                  ],
                  showSelectedIcon: false,
                  selected: {s.forecastDays},
                  onSelectionChanged: (v) => store.updateSettings(s.copyWith(forecastDays: v.first)),
                ),
              ],
            ),
          ),
        ),

        header('Calendars'),
        Card(
          child: store.data?.calendarAllowed != true
              ? ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: const Text('Allow calendar access'),
                  subtitle: const Text(
                    'Shows Google and other calendars on this phone',
                  ),
                  onTap: store.connectCalendar,
                )
              : store.calendars.isEmpty
              ? const ListTile(
                  title: Text('No calendars found'),
                  subtitle: Text(
                    'Add your Google account to this phone to see its calendars.',
                  ),
                )
              : _CalendarGroups(store: store),
        ),

        header('Widget'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.refresh),
                title: const Text('Refresh widget now'),
                onTap: () async {
                  await store.refresh();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Widget updated')),
                    );
                  }
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.widgets_outlined),
                title: const Text('Widget designs'),
                subtitle: const Text('Six designs to choose from'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const WidgetGalleryScreen()),
                ),
              ),
            ],
          ),
        ),

        header('About'),
        Card(
          child: ListTile(
            title: const Text('My Day'),
            subtitle: const Text(
              'Weather from Open-Meteo. Prayer times are calculated on this phone. '
              'Events come from the calendars on this phone.',
            ),
          ),
        ),
      ],
    );
  }
}

class _CitySearchDialog extends StatefulWidget {
  const _CitySearchDialog();

  @override
  State<_CitySearchDialog> createState() => _CitySearchDialogState();
}

class _CitySearchDialogState extends State<_CitySearchDialog> {
  final _service = LocationService();
  List<Place> _results = [];
  bool _busy = false;
  Timer? _debounce;

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _busy = true);
      try {
        final r = await _service.search(q);
        if (mounted) setState(() => _results = r);
      } catch (_) {
        if (mounted) setState(() => _results = []);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Choose a city'),
      content: SizedBox(
        width: 360,
        height: 360,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'City',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
              onChanged: _search,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final p in _results)
                    ListTile(
                      title: Text(p.name),
                      subtitle: Text(
                        '${p.lat.toStringAsFixed(2)}, ${p.lng.toStringAsFixed(2)}',
                      ),
                      onTap: () => Navigator.pop(context, p),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

/// The phone's calendars, grouped by account. Each group folds away, so a
/// long list doesn't fill the page.
class _CalendarGroups extends StatelessWidget {
  final DayStore store;

  const _CalendarGroups({required this.store});

  static String accountLabel(String account) {
    if (account.isEmpty ||
        account == 'account_name_local' ||
        account.toLowerCase() == 'local') {
      return 'On this phone';
    }
    return account;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = store.settings;
    final all = store.calendars.map((x) => x.id).toSet();
    bool shown(CalendarInfo c) =>
        s.calendarIds.isEmpty || s.calendarIds.contains(c.id);

    void set(Iterable<String> ids, bool on) {
      final current = s.calendarIds.isEmpty ? {...all} : {...s.calendarIds};
      on ? current.addAll(ids) : current.removeAll(ids);
      // Every calendar ticked is saved as "all", so new calendars show up too.
      store.updateSettings(
        s.copyWith(calendarIds: current.length == all.length ? {} : current),
      );
    }

    final groups = <String, List<CalendarInfo>>{};
    for (final c in store.calendars) {
      groups.putIfAbsent(accountLabel(c.account), () => []).add(c);
    }

    final tiles = <Widget>[];
    for (final entry in groups.entries) {
      final cals = entry.value;
      final on = cals.where(shown).length;
      if (tiles.isNotEmpty) tiles.add(const Divider());
      tiles.add(
        Theme(
          // No extra lines around the expanded group.
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: Checkbox(
              tristate: true,
              value: on == cals.length
                  ? true
                  : on == 0
                  ? false
                  : null,
              onChanged: (_) => set(cals.map((c) => c.id), on != cals.length),
            ),
            title: Text(
              entry.key,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text('$on of ${cals.length} shown'),
            children: [
              for (final c in cals)
                CheckboxListTile(
                  contentPadding: const EdgeInsets.only(left: 32, right: 16),
                  secondary: CircleAvatar(radius: 7, backgroundColor: c.color),
                  title: Text(
                    c.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  value: shown(c),
                  onChanged: (v) => set([c.id], v == true),
                ),
            ],
          ),
        ),
      );
    }
    return Column(children: tiles);
  }
}
