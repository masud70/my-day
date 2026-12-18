# My Day

*Everything about today, at a glance.*

A Flutter app for iPhone and Android that shows the time and date, weather,
prayer times and calendar events. It has a tab for each, a Home tab that sums
up the day, and home-screen widgets in eight designs. The Hijri date is optional
(Settings › Prayer times).

**Download:** [latest Android release](https://github.com/masud70/my-day/releases/latest) ·
**Page:** [masud70.github.io/my-day](https://masud70.github.io/my-day/)

## What's where

| Path | What it does |
|---|---|
| `lib/main.dart` | App entry, theme and the five tabs |
| `lib/screens/` | Home, Weather, Prayer, Calendar and Settings tabs |
| `lib/services/day_repository.dart` | Gathers location, weather, prayer times and events into one `DayData` |
| `lib/services/widget_sync.dart` | Saves the day as JSON for the widgets and asks them to redraw |
| `lib/services/alarm_sync.dart` | Works out the coming week's prayer alarms and hands them to Android |
| `android/.../PrayerAlarms.kt` | Prayer alarms: sets the next one, rings it (sound, vibration, Stop button) |
| `lib/services/background.dart` | Background refresh every 15 minutes (workmanager) |
| `lib/screens/widget_gallery_screen.dart` | Settings › Widget designs: a preview of each design with an Add button |
| `android/app/src/main/kotlin/.../MyDayWidgets.kt` | All Android widgets: one provider class per design, one renderer for all of them; event lists scroll (rows come from `EventsWidgetService`) |
| `site/` | The app's page, published to GitHub Pages |
| `.github/workflows/` | `release.yml` builds and releases the APK; `pages.yml` publishes the page |
| `tool/gen_widgets.py` | Generates the Android widget layouts, drawables and provider files (see below) |
| `assets/widgets/` | Preview pictures for the Widget designs page |
| `assets/fonts/` | Inter and Space Grotesk, cut down to Latin and bundled (no download at startup) |
| `ios/MyDayWidget/MyDayWidget.swift` | iPhone widget (medium shows everything, with "+N more" for events since iPhone widgets cannot scroll; small shows the clock, date, temperature and current or next prayer) |

### Data sources

- **Weather:** [Open-Meteo](https://open-meteo.com). Free, no API key. The
  forecast covers 7, 14 or 30 days (Settings › Weather). Open-Meteo forecasts
  at most 16 days, so days 17–30 come from its long-range ECMWF EC46 model and
  are marked as an outlook. The outlook is cached for 6 hours.
- **Prayer times:** calculated on the phone with the `adhan` package, so they
  work offline. You can change the method and the Asr time in Settings.
- **Calendar:** the calendars on the phone, read with `device_calendar`.
  Google Calendar appears once the Google account is on the phone. Android
  does this by default. On iPhone, add the account under Settings › Apps ›
  Calendar › Calendar Accounts.
- **Hijri date:** the `hijri` package, with a ±2-day adjustment in Settings.

### Widget designs (Android)

| Design | Size | Shows | Tap opens |
|---|---|---|---|
| Classic | 4×3 | One surface, three sections: time and date with the weather, prayer times, and the next 7 days of events grouped by day (scroll; hidden on very short widgets) | Each part opens its tab |
| Glance | 4×1 | Time, date, next prayer, temperature | Each part opens its tab |
| Prayer | 4×2 | Next prayer large, progress through the current one, all five times | Prayer |
| Agenda | 4×3 | Big date, weather, next prayer, the next 7 days of events grouped by day (scroll) | Calendar / Weather |
| Forecast | 4×2 | Weather with the next six hours, time, next prayer | Weather |
| Square | 2×2 | Time, date, temperature, next prayer | Home |
| Time & weather | 4×1 | Classic's first section on its own: time and date with the weather | Home / Weather |
| Prayers & events | 4×2 | Classic's other two sections: prayer times and the week's events (hidden on very short widgets) | Prayer / Calendar |

The **Add** buttons in Settings › Widget designs ask the launcher to place
the widget. On Xiaomi, Redmi and POCO phones, MIUI silently ignores that until
My Day has **Other permissions › Home screen shortcuts**; the app checks for
this and opens that page. The widgets use the app's fonts (`res/font`); MIUI
draws widgets in the phone's system font instead.

The background's colour and opacity are settings (Settings › Widget designs ›
Background colour, and Background opacity, 90% to start). Each layout draws
its background as an `ImageView` under the content (`widget_bg`); the renderer
sets its alpha and, for a chosen colour, tints it. Text has to suit the
colour, so `tool/gen_widgets.py` writes two copies of every layout, `_ondark`
(light text) and `_onlight` (dark text), and the renderer picks one from the
colour's luminance. With no colour chosen, each design keeps its own colours,
light or dark with the system; on Android 12 and later Classic takes its
colour from the wallpaper (Material You; `res/color-v31`,
`res/color-night-v31`). The iPhone widget takes the chosen colour too.

Times always read "AM"/"PM", whatever the phone's language: some English
locales write "a.m.", so the widgets set the AM/PM text themselves.

Taps open the app with a `myday://<tab>` link. The next prayer shows as
"Fajr at 5:49 AM", and as a countdown in its last 30 minutes.

The layouts are generated. Edit `tool/gen_widgets.py`, then run:

```sh
python3 tool/gen_widgets.py android/app/src/main/res
```

### When data is updated

The app opens with what it saved last time, so nothing waits for GPS or the
network. It then updates each kind of data on its own schedule
(`lib/state/day_store.dart`). The screens and the widget change only when
something did:

| Data | Updated while the app is open |
|---|---|
| Location | On opening, then every 5 minutes. The place name is looked up only after moving more than 1 km. |
| Weather | Every minute, and straight away after a move or a change of unit or forecast length. |
| Events | Every minute, and on coming back to the app. They're saved, so they show at once on the next open. |
| Prayer times | Calculated on the phone, once per day, place and method. |

The refresh button (top right) and pull to refresh update everything at once.

### How the widget stays current

The app writes one JSON payload with today's and tomorrow's prayer times,
the next 7 days of events, weather and labels. The widgets draw the clock themselves and work
out the current prayer from the saved times:

- **Android:** `TextClock` keeps the time and date live, and a `Chronometer`
  runs the prayer countdown. The app schedules a widget redraw at every prayer
  time, 30 minutes before each, at event starts and ends, at noon (for
  AM/PM) and at midnight (`HomeWidget.scheduleWidgetUpdates`), so the widget
  changes on time. The countdown always ticks with seconds; "Show seconds"
  is for the clock only.
- **iPhone:** the widget's timeline has one entry per minute for 90 minutes,
  then WidgetKit asks for a new timeline. The countdown to the next prayer
  ticks on its own.

While the app is open, the weather refreshes every minute. In the background,
a task refreshes weather and events every 15 minutes, the shortest period
Android allows; Open-Meteo's current conditions change every 15 minutes anyway.
iOS decides when background tasks actually run, so opening the app always
refreshes too.

### Prayer alarms (Android)

In the Prayer tab, the bell next to each prayer sets its alarm: off, vibrate
only, sound only, or sound and vibrate. The sound is the phone's alarm sound
(it rings for a minute) or an adhan file picked on the phone (copied into the
app, played to its end). It plays on the alarm volume, so it rings in silent
mode and Do Not Disturb, like any alarm clock. A notification shows the prayer
with a Stop button; "Play" in the Alarm sound card tests the sound.

The app works out the next 7 days of alarms (`AlarmSync.plan`) and saves them
with home_widget. Android keeps one exact alarm clock set, for the next one
(`AlarmManager.setAlarmClock`, so it rings on time in Doze and shows in the
status bar). When it rings, `AlarmService` plays and vibrates as a foreground
service, and the receiver sets the following alarm. The alarm is set again
after a reboot, a time or time zone change, an app update, and whenever the
app or the 15-minute background task saves new alarms, so the week stays
topped up with the app closed. An alarm more than 10 minutes late (the phone
was off) is skipped. The iPhone app has no alarms yet.

## Run it

```sh
flutter pub get
flutter run            # Android device or emulator
```

Small release APK for 64-bit Android phones (about 10 MB):

```sh
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --obfuscate --split-debug-info=build/symbols
# -> build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Keep `build/symbols` if you want readable crash stack traces
(`flutter symbolize`).

## Releases

Every push to `main` that changes the app builds it on GitHub Actions and
publishes a release (`.github/workflows/release.yml`). The version name comes
from `pubspec.yaml` and the build number is the workflow run number, so each
release installs over the previous one. Each release has `my-day.apk` (64-bit
phones) and `my-day-armv7.apk` (older 32-bit phones). The page links to
`releases/latest/download/my-day.apk`, so it always offers the newest build.
Changes to `site/` publish the page (`.github/workflows/pages.yml`).

### Signing key

Releases must all be signed with the same key, or Android refuses to install
an update over an earlier version. The key is kept out of the repository:

1. The keystore and its passwords are in `~/.my-day/` (`release.jks` and
   `key.properties`). Back both up somewhere safe. Losing them means people
   have to uninstall the app before they can install a new version.
2. Put them in the repository's Actions secrets: `ANDROID_KEYSTORE_BASE64`,
   `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.
   With the GitHub CLI signed in, `tool/set_release_secrets.sh` does it.
3. To sign local release builds with it too, copy `~/.my-day/key.properties`
   to `android/key.properties` (ignored by git).

Without the secrets, the workflow still builds and releases, but signs with a
temporary debug key and says so in a warning.

## iPhone: one-time Xcode setup

The iPhone widget needs full **Xcode** from the App Store. The Command Line
Tools alone are not enough. The widget is a separate extension target, and
that has to be added in Xcode once:

1. Open `ios/Runner.xcworkspace` in Xcode.
2. **File › New › Target… › Widget Extension.** Name it `MyDayWidget`. Leave
   *Include Live Activity* and *Include Configuration App Intent* unticked.
   When asked, activate the scheme.
3. Xcode creates a `MyDayWidget` group with sample files. Delete the sample
   Swift files (choose *Move to Trash*). Then drag
   `ios/MyDayWidget/MyDayWidget.swift` into the group, ticking only the
   **MyDayWidget** target.
4. Set the widget target's **Minimum Deployments** to iOS 17.0.
5. **App Group** (lets the app and the widget share data). For both the
   **Runner** and **MyDayWidget** targets, open *Signing & Capabilities*, click
   **+ Capability › App Groups** and add `group.app.myday.shared`. The
   entitlements files are already in `ios/Runner/Runner.entitlements` and
   `ios/MyDayWidget/MyDayWidget.entitlements`. Point each target's *Code
   Signing Entitlements* build setting at its file.
6. Choose your Apple developer team for both targets.
7. In the Runner target, under *Build Phases*, drag **Embed Foundation
   Extensions** above **Run Script** (Thin Binary). This avoids a "Cycle
   inside Runner" build error.
8. Run on a device. Then touch and hold the home screen, tap **Edit › Add
   Widget** and choose **My Day**.

If you change the bundle ID (`app.myday.myDay`), use a matching App Group
everywhere: `WidgetSync.appGroup` in Dart, `appGroup` in the Swift file and
both entitlements files.
