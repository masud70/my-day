import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/day_store.dart';
import '../theme.dart';
import '../ui/components.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late DateTime _selected;
  int _direction = 1; // which way the last month change went, for the slide
  Future<List<CalEvent>>? _events;
  Object? _loadedFor;

  /// Months already read, so swiping back is instant. Cleared when the
  /// events change.
  final _months = <DateTime, Future<List<CalEvent>>>{};
  int _version = -1;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = DateTime(now.year, now.month, now.day);
  }

  void _load(DayStore store) {
    // Read again only when the month or the events change.
    if (store.eventsVersion != _version) {
      _version = store.eventsVersion;
      _months.clear();
    }
    final key = (_month, _version);
    if (key == _loadedFor) return;
    _loadedFor = key;
    final first = _month.subtract(const Duration(days: 7));
    final last = DateTime(_month.year, _month.month + 1).add(const Duration(days: 7));
    _events = _months[_month] ??= store.eventsBetween(first, last);
  }

  void _shiftMonth(int by) {
    setState(() {
      _direction = by;
      _month = DateTime(_month.year, _month.month + by);
      final now = DateTime.now();
      _selected = _month.year == now.year && _month.month == now.month
          ? DateTime(now.year, now.month, now.day)
          : _month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DayStore>();
    final theme = Theme.of(context);

    if (store.data != null && !store.data!.calendarAllowed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.event_available_outlined, size: 48),
              const SizedBox(height: 12),
              Text('See your Google Calendar here', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                'My Day reads the calendars on this phone, including Google accounts you have added to it.',
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: store.connectCalendar, child: const Text('Allow calendar access')),
            ],
          ),
        ),
      );
    }

    _load(store);
    return FutureBuilder<List<CalEvent>>(
      future: _events,
      builder: (context, snap) {
        final events = snap.data ?? const <CalEvent>[];
        final dayEvents = events.where((e) => e.occursOn(_selected)).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            SectionCard(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => _shiftMonth(-1),
                        icon: const Icon(Icons.chevron_left),
                        tooltip: 'Previous month',
                      ),
                      Expanded(
                        child: Text(
                          DateFormat('MMMM yyyy').format(_month),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => _shiftMonth(1),
                        icon: const Icon(Icons.chevron_right),
                        tooltip: 'Next month',
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Swipe left for the next month, right for the previous one.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v < -150) _shiftMonth(1);
                      if (v > 150) _shiftMonth(-1);
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      transitionBuilder: (child, animation) {
                        final incoming = child.key == ValueKey(_month);
                        final from = Offset(incoming ? _direction * 0.35 : -_direction * 0.35, 0);
                        return ClipRect(
                          child: SlideTransition(
                            position: Tween(begin: from, end: Offset.zero).animate(animation),
                            child: FadeTransition(opacity: animation, child: child),
                          ),
                        );
                      },
                      child: _MonthGrid(
                        key: ValueKey(_month),
                        month: _month,
                        selected: _selected,
                        events: events,
                        onSelect: (d) => setState(() => _selected = d),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: DateFormat('EEEE, d MMMM').format(_selected),
              child: snap.connectionState == ConnectionState.waiting && events.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : dayEvents.isEmpty
                      ? Text('No events.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant))
                      : Column(
                          children: [
                            for (final e in dayEvents) EventRow(event: e, use24h: store.settings.use24h),
                          ],
                        ),
            ),
          ],
        );
      },
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selected;
  final List<CalEvent> events;
  final ValueChanged<DateTime> onSelect;

  const _MonthGrid({super.key, required this.month, required this.selected, required this.events, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Weeks start on Sunday.
    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday % 7));
    final days = [for (var i = 0; i < 42; i++) DateTime(start.year, start.month, start.day + i)];
    final weeks = days.last.month != month.month && days[35].month != month.month ? 5 : 6;

    return Column(
      children: [
        Row(
          children: [
            for (final l in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
              Expanded(
                child: Center(
                  child: Text(l, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var w = 0; w < weeks; w++)
          Row(
            children: [
              for (final d in days.sublist(w * 7, w * 7 + 7))
                Expanded(child: _DayCell(
                  day: d,
                  inMonth: d.month == month.month,
                  isToday: d == today,
                  isSelected: d == selected,
                  dots: events.where((e) => e.occursOn(d)).take(3).map((e) => e.color).toList(),
                  onTap: () => onSelect(d),
                )),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  final DateTime day;
  final bool inMonth, isToday, isSelected;
  final List<Color> dots;
  final VoidCallback onTap;

  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.dots,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = isSelected
        ? Brand.midnight
        : inMonth
            ? theme.colorScheme.onSurface
            : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5);
    return Semantics(
      button: true,
      selected: isSelected,
      label: DateFormat('EEEE d MMMM').format(day),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 48,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected ? Brand.sunrise : null,
            borderRadius: BorderRadius.circular(14),
            border: isToday && !isSelected ? Border.all(color: Brand.sunrise, width: 1.5) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('${day.day}', style: TextStyle(color: fg, fontWeight: isToday ? FontWeight.w700 : FontWeight.w500)),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in dots)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(color: isSelected ? Brand.midnight : c, shape: BoxShape.circle),
                    ),
                  if (dots.isEmpty) const SizedBox(height: 5),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
