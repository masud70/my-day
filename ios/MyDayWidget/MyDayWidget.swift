import SwiftUI
import WidgetKit

// The app writes this JSON with home_widget (lib/services/widget_sync.dart).
private let appGroup = "group.app.myday.shared"
private let payloadKey = "payload"

// MARK: - Data

struct Payload: Decodable {
    struct Weather: Decodable {
        let temp: Int
        let feels: Int?
        let code: Int
        let isDay: Bool
        let icon: String
        let desc: String
    }

    struct Prayer: Decodable {
        let name: String
        let at: Double
        let prayer: Bool
        var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }

    struct Event: Decodable {
        let title: String
        let start: Double
        let end: Double
        let allDay: Bool
        let color: String
        /// The day it is listed under (yyyy-MM-dd); only in "upcoming".
        let day: String?
        var startDate: Date { Date(timeIntervalSince1970: start / 1000) }
        var endDate: Date { Date(timeIntervalSince1970: end / 1000) }
    }

    struct Day: Decodable {
        let key: String
        let date: String
        let dateShort: String
        let hijri: String
        let hijriShort: String
        let hi: Int?
        let lo: Int?
        let sunset: Double?
        let prayers: [Prayer]
        let events: [Event]
    }

    let place: String
    let use24h: Bool
    let showSeconds: Bool?
    let showHijri: Bool?
    /// The background colour chosen in the app ("#RRGGBB"), or nil for the usual one.
    let bg: String?
    let unit: String?
    let calendarAllowed: Bool?
    let weather: Weather?
    let days: [Day]
    /// The coming week's events, in order.
    let upcoming: [Event]?

    static func load() -> Payload? {
        guard let text = UserDefaults(suiteName: appGroup)?.string(forKey: payloadKey),
              let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Payload.self, from: data)
    }
}

/// What one moment of the widget shows: today's data seen at [now].
struct DayState {
    let now: Date
    let payload: Payload?

    private static let keyFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var todayIndex: Int? {
        let key = Self.keyFormat.string(from: now)
        return payload?.days.firstIndex { $0.key == key }
    }

    var today: Payload.Day? { todayIndex.map { payload!.days[$0] } }

    var tomorrow: Payload.Day? {
        guard let i = todayIndex, let days = payload?.days, i + 1 < days.count else { return nil }
        return days[i + 1]
    }

    var prayers: [Payload.Prayer] { today?.prayers.filter(\.prayer) ?? [] }

    /// The prayer whose time has begun. None between sunrise and Dhuhr.
    var current: Payload.Prayer? {
        guard let last = today?.prayers.last(where: { $0.date <= now }), last.prayer else { return nil }
        return last
    }

    var next: Payload.Prayer? {
        prayers.first { $0.date > now } ?? tomorrow?.prayers.first(where: \.prayer)
    }

    /// Events still to come this week (today's only, from an older app).
    var events: [Payload.Event] {
        let startOfToday = Calendar.current.startOfDay(for: now)
        return (payload?.upcoming ?? today?.events ?? []).filter {
            $0.allDay ? ($0.endDate > startOfToday || $0.endDate == $0.startDate) : $0.endDate > now
        }
    }

    /// "Tomorrow" or e.g. "Sat 19" for an event not listed under today.
    func dayPrefix(_ e: Payload.Event) -> String? {
        let cal = Calendar.current
        let day = cal.startOfDay(for: e.startDate)
        let today = cal.startOfDay(for: now)
        guard day > today else { return nil }
        if cal.isDate(day, inSameDayAs: cal.date(byAdding: .day, value: 1, to: today)!) { return "Tomorrow" }
        return format(day, "EEE d")
    }

    var use24h: Bool { payload?.use24h ?? false }
    var showSeconds: Bool { payload?.showSeconds ?? true }
    var showHijri: Bool { payload?.showHijri ?? false }
    var unit: String { "°" + (payload?.unit ?? "C") }

    /// For a ticking clock with seconds: Text(anchor, style: .timer) counts up
    /// from the anchor, so an anchor this far back shows the time of day.
    /// Each timeline entry (one a minute) gets its own anchor.
    var clockAnchor: Date {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: now)
        let shown = use24h ? hour : (hour % 12 == 0 ? 12 : hour % 12)
        let startOfHour = cal.dateInterval(of: .hour, for: now)?.start ?? now
        return startOfHour.addingTimeInterval(-Double(shown) * 3600)
    }

    var noEventsTitle: String {
        if payload?.calendarAllowed == false { return "Calendar not connected" }
        return "No events this week"
    }

    func clock(_ d: Date) -> String { format(d, use24h ? "HH:mm" : "h:mm") }
    func time(_ d: Date) -> String { format(d, use24h ? "HH:mm" : "h:mm a") }
    var amPm: String { use24h ? "" : format(now, "a") }

    func format(_ d: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.dateFormat = pattern
        // Always "AM"/"PM", never "a.m." as some locales write it.
        f.amSymbol = "AM"
        f.pmSymbol = "PM"
        return f.string(from: d)
    }
}

// MARK: - Timeline

struct DayEntry: TimelineEntry {
    let date: Date
    let payload: Payload?
    var state: DayState { DayState(now: date, payload: payload) }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(date: .now, payload: nil) }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(DayEntry(date: .now, payload: Payload.load()))
    }

    /// One entry a minute for the next 90 minutes keeps the clock and the
    /// prayer highlight current; WidgetKit then asks again.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let payload = Payload.load()
        let start = Calendar.current.dateInterval(of: .minute, for: .now)?.start ?? .now
        let entries = (0..<90).map { DayEntry(date: start.addingTimeInterval(Double($0) * 60), payload: payload) }
        completion(Timeline(entries: entries, policy: .after(start.addingTimeInterval(90 * 60))))
    }
}

// MARK: - Style

private enum Palette {
    static let midnight = Color(red: 0x16 / 255, green: 0x21 / 255, blue: 0x3E / 255)
    static let sunrise = Color(red: 0xF5 / 255, green: 0xA5 / 255, blue: 0x24 / 255)
    static let daylight = Color(red: 0xFF / 255, green: 0xF4 / 255, blue: 0xE0 / 255)
    static let slate = Color(red: 0x5B / 255, green: 0x64 / 255, blue: 0x78 / 255)
    static let nightMuted = Color(red: 0xAE / 255, green: 0xB6 / 255, blue: 0xC8 / 255)
    static let line = Color(red: 0xE3 / 255, green: 0xE6 / 255, blue: 0xEE / 255)
    static let nightLine = Color(red: 0x2C / 255, green: 0x3A / 255, blue: 0x5C / 255)
}

private struct Theme {
    /// Light text (on a dark background) or dark text.
    let dark: Bool
    /// A background colour chosen in the app.
    var custom: Color? = nil

    /// The phone's mode, or the chosen colour with text that suits it:
    /// dark text on colours above about 21% luminance, light text otherwise.
    init(scheme: ColorScheme, hex: String?) {
        if let hex, hex.hasPrefix("#"), let v = UInt64(hex.dropFirst(), radix: 16) {
            let r = Double((v >> 16) & 0xFF) / 255, g = Double((v >> 8) & 0xFF) / 255, b = Double(v & 0xFF) / 255
            func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            let luminance = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
            dark = luminance <= 0.21
            custom = Color(red: r, green: g, blue: b)
        } else {
            dark = scheme == .dark
        }
    }

    var bg: Color { custom ?? (dark ? Palette.midnight : .white) }
    var fg: Color { dark ? Palette.daylight : Palette.midnight }
    var muted: Color { custom != nil ? fg.opacity(0.7) : (dark ? Palette.nightMuted : Palette.slate) }
    var line: Color { custom != nil ? fg.opacity(0.2) : (dark ? Palette.nightLine : Palette.line) }
}

private func weatherSymbol(_ key: String) -> String {
    switch key {
    case "sun": return "sun.max"
    case "moon": return "moon.stars"
    case "rain": return "cloud.rain"
    case "snow": return "cloud.snow"
    case "storm": return "cloud.bolt.rain"
    case "fog": return "cloud.fog"
    default: return "cloud"
    }
}

private extension Color {
    init(hex: String) {
        var v: UInt64 = 0x5B8DEF
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: - Views

struct MyDayWidgetView: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let theme = Theme(scheme: scheme, hex: entry.payload?.bg)
        Group {
            if entry.payload == nil {
                VStack(spacing: 6) {
                    Text("My Day").font(.headline)
                    Text("Open the app to set up your day.").font(.caption).foregroundStyle(theme.muted)
                }
            } else {
                switch family {
                case .systemSmall: SmallView(s: entry.state, t: theme)
                default: MediumView(s: entry.state, t: theme)
                }
            }
        }
        .foregroundStyle(theme.fg)
        .containerBackground(theme.bg, for: .widget)
        .widgetURL(tabURL(family == .systemSmall ? "home" : "calendar"))
    }
}

private struct PrayerRow: View {
    let s: DayState
    let t: Theme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(s.prayers, id: \.name) { p in
                let on = p.name == s.current?.name
                VStack(spacing: 2) {
                    Text(p.name).font(.system(size: 10, weight: .medium)).foregroundStyle(on ? Palette.midnight : t.muted)
                    // "7:42" with a smaller "AM" after it.
                    (Text(s.clock(p.date)).font(.system(size: 13, weight: .bold))
                        + Text(s.use24h ? "" : " " + s.format(p.date, "a")).font(.system(size: 8, weight: .semibold)))
                        .monospacedDigit()
                        .foregroundStyle(on ? Palette.midnight : t.fg)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(on ? Palette.sunrise : .clear, in: RoundedRectangle(cornerRadius: 9))
            }
        }
    }
}

/// The time of day, ticking every second when seconds are on.
private struct ClockText: View {
    let s: DayState
    let size: CGFloat

    var body: some View {
        if s.showSeconds {
            // A timer counting up from the anchor reads as the time, e.g. 8:19:50.
            Text(s.clockAnchor, style: .timer)
                .font(.system(size: size, weight: .bold, design: .rounded))
                .monospacedDigit()
                // Timer text otherwise takes all the width it is offered.
                .frame(width: size * 3.9, alignment: .leading)
        } else {
            Text(s.clock(s.now)).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
        }
    }
}

/// "Fajr at 7:42 AM"; in the last 30 minutes a countdown, "Fajr in 12:05"
/// with seconds or "Fajr in 12 min" without.
private struct NextPrayerLine: View {
    let s: DayState
    let t: Theme

    var body: some View {
        if let next = s.next {
            HStack(spacing: 3) {
                if next.date.timeIntervalSince(s.now) <= 30 * 60 {
                    Text("\(next.name) in").foregroundStyle(t.muted)
                    Text(next.date, style: .timer)
                        .bold()
                        .monospacedDigit()
                        .foregroundStyle(Palette.sunrise)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 74, alignment: .trailing)
                } else {
                    Text("\(next.name) at \(s.time(next.date))").foregroundStyle(t.muted)
                }
            }
            .font(.system(size: 11))
            .lineLimit(1)
        }
    }
}

/// Opens the app on one tab, e.g. myday://weather (read by home_widget).
private func tabURL(_ tab: String) -> URL { URL(string: "myday://\(tab)?homeWidget")! }

private struct EventLine: View {
    let e: Payload.Event
    let s: DayState

    var body: some View {
        let live = !e.allDay && e.startDate <= s.now
        HStack(spacing: 8) {
            Circle().fill(Color(hex: e.color)).frame(width: 8, height: 8)
            if let day = s.dayPrefix(e) {
                Text(day).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            }
            Text(e.allDay ? "All day" : live ? "Now" : s.time(e.startDate))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(live ? Palette.sunrise : .primary)
                .monospacedDigit()
            Text(e.title).font(.system(size: 12)).lineLimit(1)
        }
    }
}

/// Full-width widget (about a fifth of the screen height): time and weather,
/// the five prayers, then the next event and a live countdown to the next
/// prayer. Widgets can't scroll on iPhone, so the rest of the events are
/// counted ("+2 more").
private struct MediumView: View {
    let s: DayState
    let t: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Link(destination: tabURL("weather")) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(s.today?.dateShort ?? "").font(.system(size: 12, weight: .semibold))
                        if s.showHijri {
                            Text(s.today?.hijriShort ?? "").font(.system(size: 11)).foregroundStyle(t.muted)
                        }
                        Spacer(minLength: 6)
                        Label(s.payload?.place.components(separatedBy: ",").first ?? "", systemImage: "mappin")
                            .font(.system(size: 11))
                            .foregroundStyle(t.muted)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        ClockText(s: s, size: 28)
                        if !s.amPm.isEmpty {
                            Text(s.amPm).font(.system(size: 11, weight: .semibold)).foregroundStyle(t.muted)
                        }
                        Spacer(minLength: 6)
                        if let w = s.payload?.weather {
                            Image(systemName: weatherSymbol(w.icon)).font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.sunrise)
                            Text("\(w.temp)\(s.unit)").font(.system(size: 24, weight: .bold, design: .rounded))
                        }
                    }
                    if let w = s.payload?.weather {
                        HStack {
                            Text(w.feels.map { "\(w.desc) · Feels like \($0)\(s.unit)" } ?? w.desc)
                            Spacer(minLength: 6)
                            if let hi = s.today?.hi, let lo = s.today?.lo { Text("H \(hi)° · L \(lo)°") }
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(t.muted)
                    }
                }
                .lineLimit(1)
            }
            Link(destination: tabURL("prayer")) { PrayerRow(s: s, t: t) }
            HStack(spacing: 8) {
                if let e = s.events.first {
                    EventLine(e: e, s: s)
                    if s.events.count > 1 {
                        Text("+\(s.events.count - 1) more this week").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.muted)
                    }
                } else {
                    (Text(s.noEventsTitle).bold().foregroundColor(t.fg) + Text(s.payload?.calendarAllowed == false ? " · Open My Day" : ""))
                        .font(.system(size: 11)).foregroundStyle(t.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                NextPrayerLine(s: s, t: t).layoutPriority(1)
            }
        }
    }

}

private struct SmallView: View {
    let s: DayState
    let t: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                ClockText(s: s, size: s.showSeconds ? 24 : 30)
                Text(s.amPm).font(.system(size: 11, weight: .semibold)).foregroundStyle(t.muted)
            }
            Text(s.today?.dateShort ?? "").font(.system(size: 13, weight: .semibold))
            if let w = s.payload?.weather {
                Label("\(w.temp)\(s.unit)", systemImage: weatherSymbol(w.icon)).font(.system(size: 13, weight: .semibold))
            }
            Spacer(minLength: 0)
            if let p = s.current ?? s.next {
                let on = s.current != nil
                HStack {
                    Text(p.name).font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(s.time(p.date)).font(.system(size: 12, weight: .bold)).monospacedDigit()
                }
                .foregroundStyle(on ? Palette.midnight : t.fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(on ? Palette.sunrise : t.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Widget

struct MyDayWidget: Widget {
    // Must match WidgetSync.iosKind in lib/services/widget_sync.dart.
    let kind = "MyDayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MyDayWidgetView(entry: entry)
        }
        .configurationDisplayName("My Day")
        .description("Time, weather, prayer times and the week's events.")
        .supportedFamilies([.systemMedium, .systemSmall])
    }
}

@main
struct MyDayWidgetBundle: WidgetBundle {
    var body: some Widget {
        MyDayWidget()
    }
}
