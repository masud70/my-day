import 'dart:async';

import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/calendar_screen.dart';
import 'screens/home_screen.dart';
import 'screens/prayer_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/weather_screen.dart';
import 'services/background.dart';
import 'services/widget_sync.dart';
import 'state/day_store.dart';
import 'theme.dart';
import 'ui/components.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = DayStore();
  // Draw the first frame straight away; everything else follows.
  runApp(ChangeNotifierProvider.value(value: store, child: const MyDayApp()));
  await WidgetSync.init();
  store.init();
  try {
    await scheduleBackgroundRefresh();
  } catch (_) {
    // Background refresh is optional; the app works without it.
  }
}

class MyDayApp extends StatelessWidget {
  const MyDayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Day',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppTab _tab = AppTab.home;
  StreamSubscription<Uri?>? _widgetTaps;

  void _open(AppTab tab) => setState(() => _tab = tab);

  @override
  void initState() {
    super.initState();
    // A tap on part of the home-screen widget opens the matching tab,
    // e.g. myday://weather.
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_openFromWidget);
    _widgetTaps = HomeWidget.widgetClicked.listen(_openFromWidget);
  }

  @override
  void dispose() {
    _widgetTaps?.cancel();
    super.dispose();
  }

  void _openFromWidget(Uri? uri) {
    if (uri == null || !mounted) return;
    final tab = AppTab.values.where((t) => t.name == uri.host).firstOrNull;
    if (tab != null) _open(tab);
  }

  static const _titles = {
    AppTab.weather: 'Weather',
    AppTab.prayer: 'Prayer times',
    AppTab.calendar: 'Calendar',
    AppTab.settings: 'Settings',
  };

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onOpen: _open),
      const WeatherScreen(),
      PrayerScreen(onOpenSettings: () => _open(AppTab.settings)),
      const CalendarScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      appBar: _tab == AppTab.home
          ? null
          : AppBar(
              toolbarHeight: 64,
              title: Text(_titles[_tab]!, style: Theme.of(context).textTheme.headlineSmall),
              actions: const [RefreshButton(), SizedBox(width: 8)],
            ),
      body: SafeArea(
        top: _tab == AppTab.home,
        child: IndexedStack(index: _tab.index, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (i) => _open(AppTab.values[i]),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.wb_cloudy_outlined), selectedIcon: Icon(Icons.wb_cloudy), label: 'Weather'),
          NavigationDestination(icon: Icon(Icons.mosque_outlined), selectedIcon: Icon(Icons.mosque), label: 'Prayer'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Calendar'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
