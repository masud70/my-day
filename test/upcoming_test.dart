import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_day/models/models.dart';
import 'package:my_day/services/day_repository.dart';

CalEvent ev(String title, DateTime start, DateTime end, {bool allDay = false}) => CalEvent(
      title: title,
      start: start,
      end: end,
      allDay: allDay,
      color: const Color(0xFF5B8DEF),
      calendarName: 'Test',
    );

DayData data(List<CalEvent> events) => DayData(
      place: null,
      weather: null,
      today: null,
      tomorrow: null,
      events: events,
      calendarAllowed: true,
      builtAt: DateTime(2026, 12, 17, 12),
    );

void main() {
  final now = DateTime(2026, 12, 17, 12); // Thursday noon

  test('groups the coming week by day and drops what is over', () {
    final d = data([
      ev('Holiday', DateTime(2026, 12, 17), DateTime(2026, 12, 18), allDay: true),
      ev('Breakfast', DateTime(2026, 12, 17, 8), DateTime(2026, 12, 17, 9)), // over
      ev('Lunch', DateTime(2026, 12, 17, 11, 30), DateTime(2026, 12, 17, 13)), // under way
      ev('Gym', DateTime(2026, 12, 18, 7), DateTime(2026, 12, 18, 8)),
      ev('Trip', DateTime(2026, 12, 16), DateTime(2026, 12, 20), allDay: true), // started yesterday
      ev('Dinner', DateTime(2026, 12, 23, 19), DateTime(2026, 12, 23, 21)), // day 7
      ev('Too far', DateTime(2026, 12, 24, 9), DateTime(2026, 12, 24, 10)), // day 8
    ]);
    final g = d.upcoming(now);
    expect(g.map((x) => x.day).toList(), [DateTime(2026, 12, 17), DateTime(2026, 12, 18), DateTime(2026, 12, 23)]);
    expect(g[0].events.map((e) => e.title), ['Holiday', 'Lunch', 'Trip']);
    expect(g[1].events.map((e) => e.title), ['Gym']);
    expect(g[2].events.map((e) => e.title), ['Dinner']);
  });

  test('an all-day event that ended at midnight is gone', () {
    final d = data([ev('Yesterday', DateTime(2026, 12, 16), DateTime(2026, 12, 17), allDay: true)]);
    expect(d.upcoming(now), isEmpty);
  });
}
