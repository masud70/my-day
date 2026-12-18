import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../models/settings.dart';
import '../services/alarm_sync.dart';
import '../services/day_repository.dart';
import '../services/widget_sync.dart';
import 'job.dart';

/// App-wide state: settings, the day's data and a clock.
///
/// The app opens with what was saved last time, so nothing waits on GPS or
/// the network. Each kind of data then updates on its own schedule while the
/// app is open, and the screens and widget change only if something did:
///
/// | Data         | Updated                                              |
/// |--------------|------------------------------------------------------|
/// | Location     | on open, then every 5 minutes                        |
/// | Weather      | every minute, and at once after moving               |
/// | Events       | every minute, and on coming back to the app          |
/// | Prayer times | calculated once per day, place and method            |
class DayStore extends ChangeNotifier with WidgetsBindingObserver {
  final repo = DayRepository();

  static const locationEvery = Duration(minutes: 5);
  static const weatherEvery = Duration(minutes: 1);
  static const eventsEvery = Duration(minutes: 1);

  AppSettings settings = const AppSettings();
  DayData? data;
  List<CalendarInfo> calendars = [];

  /// True while a refresh asked for by the person runs (the refresh button
  /// spins). Scheduled updates happen quietly.
  bool refreshing = false;
  String? error;
  DateTime now = DateTime.now();

  /// Goes up each time the calendars' events change (or calendars are
  /// chosen), so screens showing other ranges know to read them again.
  int eventsVersion = 0;

  Place? _place;
  Weather? _weather;
  List<CalEvent> _events = const [];
  bool _calendarAllowed = false;

  Timer? _ticker;
  Timer? _pushSoon;
  bool _foreground = true;
  DateTime _locatedAt = DateTime(2000);
  DateTime _weatherAt = DateTime(2000);
  DateTime _eventsAt = DateTime(2000);
  // Screens show a spinner while these run, so tell them when they finish.
  late final _locating = Job(onDone: notifyListeners);
  late final _fetchingWeather = Job(onDone: notifyListeners);
  final _readingEvents = Job();

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    final st = repo.storage;
    settings = await st.loadSettings();
    _place = await st.loadPlace();
    _weather = await st.loadWeather();
    final saved = await st.loadEvents();
    if (saved != null) {
      _calendarAllowed = saved.allowed;
      _events = saved.events;
    }
    _compose(push: false);
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
    _updateDue();
    _loadCalendars();
  }

  /// Starts whatever is due. Each update runs once at a time.
  void _updateDue() {
    final t = DateTime.now();
    if (t.difference(_locatedAt) >= locationEvery) _updateLocation();
    if (t.difference(_weatherAt) >= weatherEvery) _updateWeather();
    if (t.difference(_eventsAt) >= eventsEvery) _updateEvents();
  }

  Future<void> _updateLocation({bool ask = false, bool rename = false}) => _locating.run(() async {
        _locatedAt = DateTime.now();
        final before = _place;
        // The first time, screens wait on the location: show they are loading.
        if (before == null) notifyListeners();
        try {
          final p = await repo.locate(before, ask: ask || before == null, rename: rename);
          if (!identical(p, before)) {
            _place = p;
            _compose();
            // A new place needs its own forecast.
            _weatherAt = DateTime(2000);
            await _updateWeather();
          }
        } catch (_) {}
        _setError();
      });

  /// True while the location is looked up and the weather fetched.
  bool get locating => _locating.busy;
  bool get weatherBusy => _fetchingWeather.busy;

  Future<void> _updateWeather({bool force = false}) => _fetchingWeather.run(() async {
        _weatherAt = DateTime.now();
        final place = _place;
        if (place == null) return;
        // Let screens that wait on the forecast show they are loading.
        final waiting = _weather == null || !DayRepository.weatherIsFresh(_weather!, place, settings, const Duration(days: 30));
        if (waiting) notifyListeners();
        try {
          final w = await repo.weather(place, settings, _weather, maxAge: force ? Duration.zero : weatherEvery);
          if (!identical(w, _weather)) {
            _weather = w;
            _compose();
          }
        } catch (_) {}
      });

  Future<void> _updateEvents() => _readingEvents.run(() async {
        _eventsAt = DateTime.now();
        try {
          final ev = await repo.events(settings);
          if (ev.allowed != _calendarAllowed || !_sameEvents(ev.events, _events)) {
            _calendarAllowed = ev.allowed;
            _events = ev.events;
            eventsVersion++;
            _compose();
          }
        } catch (_) {}
      });

  Future<void> _loadCalendars() async {
    try {
      calendars = await repo.calendar.calendars();
      notifyListeners();
    } catch (_) {}
  }

  static bool _sameEvents(List<CalEvent> a, List<CalEvent> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.title != y.title || x.start != y.start || x.end != y.end || x.allDay != y.allDay || x.color != y.color) {
        return false;
      }
    }
    return true;
  }

  void _setError() {
    final e = _place == null ? 'Turn on location, or pick a city in Settings.' : null;
    if (e != error) {
      error = e;
      notifyListeners();
    }
  }

  /// Rebuilds the day from the latest pieces, redraws, and (soon after)
  /// updates the widget.
  void _compose({bool push = true}) {
    data = repo.compose(
      settings: settings,
      place: _place,
      weather: _weather,
      events: _events,
      calendarAllowed: _calendarAllowed,
    );
    now = DateTime.now();
    notifyListeners();
    if (push) {
      // Several updates often land together; send the widget one.
      _pushSoon?.cancel();
      _pushSoon = Timer(const Duration(milliseconds: 400), pushWidgets);
    }
  }

  /// Sends the day to the home-screen widgets (skipped if nothing changed).
  Future<void> pushWidgets({bool force = false}) async {
    final d = data;
    if (d == null) return;
    try {
      await WidgetSync.push(d, settings, force: force);
    } catch (_) {}
    try {
      await AlarmSync.sync(_place, settings, prayers: repo.prayers);
    } catch (_) {}
  }

  void _tick() {
    final prev = now;
    now = DateTime.now();
    if (_foreground) _updateDue();
    if (now.minute == prev.minute) return;
    if (now.day != prev.day) {
      // New day: new prayer times and events.
      _compose();
      _updateEvents();
    } else {
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      // Events may have been added in another app meanwhile.
      _eventsAt = DateTime(2000);
      eventsVersion++;
      _updateDue();
      _loadCalendars();
      if (now.day != DateTime.now().day) _compose();
    }
  }

  /// Everything now: location, weather, events and the widget. Used by the
  /// refresh button and pull to refresh.
  Future<void> refresh() async {
    if (refreshing) return;
    refreshing = true;
    notifyListeners();
    try {
      await Future.wait([
        _updateLocation(ask: true),
        _updateEvents(),
        _loadCalendars(),
      ]);
      await _updateWeather(force: true);
      _setError();
      await pushWidgets(force: true);
    } finally {
      refreshing = false;
      now = DateTime.now();
      notifyListeners();
    }
  }

  Future<void> updateSettings(AppSettings s) async {
    final old = settings;
    settings = s;
    await repo.storage.saveSettings(s);
    _compose(); // prayer method, display options
    if (s.fahrenheit != old.fahrenheit || s.forecastDays != old.forecastDays) {
      await _updateWeather();
    }
    if (s.calendarIds != old.calendarIds) {
      eventsVersion++;
      await _updateEvents();
    }
  }

  Future<void> setPlace(Place p) async {
    await repo.storage.savePlace(p);
    _place = p;
    _compose();
    _setError();
    await _updateWeather();
  }

  /// Switch back to GPS after a manual city was set.
  Future<void> useCurrentLocation() async {
    final p = _place;
    if (p != null && p.manual) {
      _place = Place(lat: p.lat, lng: p.lng, name: p.name);
      await repo.storage.savePlace(_place!);
    }
    await _updateLocation(ask: true, rename: true);
    _compose();
  }

  Future<void> connectCalendar() async {
    await repo.calendar.requestPermission();
    await Future.wait([_updateEvents(), _loadCalendars()]);
  }

  Future<List<CalEvent>> eventsBetween(DateTime from, DateTime to) =>
      repo.calendar.events(from, to, only: settings.calendarIds);

  @override
  void dispose() {
    _ticker?.cancel();
    _pushSoon?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

