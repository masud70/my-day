import 'package:flutter_test/flutter_test.dart';
import 'package:my_day/models/models.dart';
import 'package:my_day/models/settings.dart';
import 'package:my_day/services/alarm_sync.dart';

void main() {
  const place = Place(lat: 41.88, lng: -87.63, name: 'Chicago');

  test('the plan has the chosen prayers for the coming week, in order', () {
    const s = AppSettings(alarms: {'Fajr': AlarmMode.both, 'Isha': AlarmMode.vibrate});
    final now = DateTime(2026, 12, 17, 12);
    final plan = AlarmSync.plan(place, s, now);

    expect(plan.map((a) => a['name']).toSet(), {'Fajr', 'Isha'});
    // Today's Fajr is over; Isha today, then both for each of the 7 days after.
    expect(plan.length, 1 + 2 * AlarmSync.days);
    expect(plan.first['name'], 'Isha');
    final times = plan.map((a) => a['at'] as int).toList();
    expect(times, [...times]..sort());
    expect(times.every((t) => t > now.millisecondsSinceEpoch), isTrue);

    final fajr = plan.firstWhere((a) => a['name'] == 'Fajr');
    expect(fajr['sound'], isTrue);
    expect(fajr['vibrate'], isTrue);
    final isha = plan.firstWhere((a) => a['name'] == 'Isha');
    expect(isha['sound'], isFalse);
    expect(isha['vibrate'], isTrue);
  });

  test('no alarms when every prayer is off', () {
    expect(AlarmSync.plan(place, const AppSettings(), DateTime(2026, 12, 17, 12)), isEmpty);
  });

  test('alarm settings survive saving and loading', () {
    const s = AppSettings(alarms: {'Asr': AlarmMode.sound}, adhanSound: true, adhanName: 'adhan.mp3');
    final back = AppSettings.fromJson(s.toJson());
    expect(back.alarmFor('Asr'), AlarmMode.sound);
    expect(back.alarmFor('Fajr'), AlarmMode.off);
    expect(back.adhanSound, isTrue);
    expect(back.adhanName, 'adhan.mp3');
  });
}
