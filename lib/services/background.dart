import 'dart:ui';

import 'package:workmanager/workmanager.dart';

import 'alarm_sync.dart';
import 'day_repository.dart';
import 'storage.dart';
import 'widget_sync.dart';

/// Must match BGTaskSchedulerPermittedIdentifiers in ios/Runner/Info.plist
/// and the identifier registered in AppDelegate.swift.
const backgroundTaskId = 'app.myday.refresh';

/// Runs in the background every 15 minutes on Android (the shortest interval
/// it allows) or when iOS allows, and refreshes the weather, events and widget.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      DartPluginRegistrant.ensureInitialized();
      final settings = await Storage().loadSettings();
      final repo = DayRepository();
      final data = await repo.load(settings: settings);
      await WidgetSync.push(data, settings);
      // Keeps the week of prayer alarms topped up while the app is closed.
      await AlarmSync.sync(data.place, settings, prayers: repo.prayers);
    } catch (_) {
      // Try again at the next run.
    }
    return true;
  });
}

Future<void> scheduleBackgroundRefresh() async {
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    backgroundTaskId,
    backgroundTaskId,
    frequency: const Duration(minutes: 15),
    // Replace any older schedule (it used to be hourly).
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    constraints: Constraints(networkType: NetworkType.connected),
  );
}
