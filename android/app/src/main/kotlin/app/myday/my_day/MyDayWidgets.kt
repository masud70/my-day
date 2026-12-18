package app.myday.my_day

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.ceil

/**
 * The widget designs. All layouts use the same view ids for the same thing,
 * so [WidgetRenderer] fills any of them; a layout leaves out what it doesn't
 * show. The layouts are written by tool/gen_widgets.py.
 */
enum class WidgetStyle(
    val layout: Layouts,
    /** Row layouts of the events list, or null when the design has no list. */
    val rowLayout: Layouts?,
    /** Where a tap on the background goes. */
    val homeTab: String,
    /** The design shows the next prayer's name on its own line. */
    val nextNameApart: Boolean = false,
) {
    CLASSIC(Layouts(R.layout.widget_main, R.layout.widget_main_ondark, R.layout.widget_main_onlight), EVENT_ROWS, "home"),
    GLANCE(Layouts(R.layout.widget_glance, R.layout.widget_glance_ondark, R.layout.widget_glance_onlight), null, "home", nextNameApart = true),
    PRAYER(Layouts(R.layout.widget_prayer, R.layout.widget_prayer_ondark, R.layout.widget_prayer_onlight), null, "prayer", nextNameApart = true),
    AGENDA(Layouts(R.layout.widget_agenda, R.layout.widget_agenda_ondark, R.layout.widget_agenda_onlight),
        Layouts(R.layout.widget_agenda_row, R.layout.widget_agenda_row_ondark, R.layout.widget_agenda_row_onlight), "calendar"),
    FORECAST(Layouts(R.layout.widget_forecast, R.layout.widget_forecast_ondark, R.layout.widget_forecast_onlight), null, "weather"),
    SQUARE(Layouts(R.layout.widget_square, R.layout.widget_square_ondark, R.layout.widget_square_onlight), null, "home"),

    /** Classic's first section on its own: time and date with the weather. */
    TOP(Layouts(R.layout.widget_top, R.layout.widget_top_ondark, R.layout.widget_top_onlight), null, "home"),

    /** Classic's other two sections: prayer times and the week's events. */
    PLAN(Layouts(R.layout.widget_plan, R.layout.widget_plan_ondark, R.layout.widget_plan_onlight), EVENT_ROWS, "prayer"),
}

private val EVENT_ROWS = Layouts(R.layout.widget_event_row, R.layout.widget_event_row_ondark, R.layout.widget_event_row_onlight)
private val DAY_HEADER = Layouts(R.layout.widget_day_header, R.layout.widget_day_header_ondark, R.layout.widget_day_header_onlight)

/**
 * Whose colours the text uses: the phone's light or dark mode (AUTO), or,
 * with a background colour chosen in the app, light text on a dark colour or
 * dark text on a light one.
 */
enum class Tone { AUTO, ON_DARK, ON_LIGHT }

/** One layout in the three tones (tool/gen_widgets.py writes the copies). */
class Layouts(private val auto: Int, private val onDark: Int, private val onLight: Int) {
    fun of(tone: Tone): Int = when (tone) {
        Tone.AUTO -> auto
        Tone.ON_DARK -> onDark
        Tone.ON_LIGHT -> onLight
    }
}

/** Text colours for a tone. */
internal class Palette(context: Context, tone: Tone) {
    private val pick = { auto: Int, dark: Int, light: Int ->
        context.getColor(
            when (tone) {
                Tone.AUTO -> auto
                Tone.ON_DARK -> dark
                Tone.ON_LIGHT -> light
            },
        )
    }
    val fg = pick(R.color.widget_fg, R.color.widget_fg_ondark, R.color.widget_fg_onlight)
    val muted = pick(R.color.widget_muted, R.color.widget_muted_ondark, R.color.widget_muted_onlight)
    val accentText = pick(R.color.widget_accent_text, R.color.widget_accent_text_ondark, R.color.widget_accent_text_onlight)
    val onAccent = context.getColor(R.color.widget_on_accent)
}

/** Base for every design: draws on update and on resize. */
abstract class MyDayWidgetBase(private val style: WidgetStyle) : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) draw(context, appWidgetManager, id, widgetData)
        if (style.rowLayout != null) {
            // The list rows come from EventsWidgetService; ask it to rebuild them.
            @Suppress("DEPRECATION")
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.events_list)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        draw(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
    }

    private fun draw(context: Context, manager: AppWidgetManager, id: Int, data: SharedPreferences) {
        val tone = Payload.load(data)?.tone ?: Tone.AUTO
        val views = RemoteViews(context.packageName, style.layout.of(tone))
        val options = manager.getAppWidgetOptions(id)
        WidgetRenderer.render(context, views, style, id, data, heightDp(context, options), widthDp(context, options))
        manager.updateAppWidget(id, views)
    }

    private fun widthDp(context: Context, options: Bundle): Int {
        val portrait = context.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        val w = options.getInt(
            if (portrait) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,
        )
        return if (w > 0) w else 360
    }

    private fun heightDp(context: Context, options: Bundle): Int {
        val portrait = context.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        val h = options.getInt(
            if (portrait) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,
        )
        return if (h > 0) h else 220
    }
}

/** Classic: everything at once. Keeps its old class name so placed widgets stay. */
class MyDayWidget : MyDayWidgetBase(WidgetStyle.CLASSIC)
class GlanceWidget : MyDayWidgetBase(WidgetStyle.GLANCE)
class PrayerWidget : MyDayWidgetBase(WidgetStyle.PRAYER)
class AgendaWidget : MyDayWidgetBase(WidgetStyle.AGENDA)
class ForecastWidget : MyDayWidgetBase(WidgetStyle.FORECAST)
class SquareWidget : MyDayWidgetBase(WidgetStyle.SQUARE)
class TopWidget : MyDayWidgetBase(WidgetStyle.TOP)
class PlanWidget : MyDayWidgetBase(WidgetStyle.PLAN)

internal data class Prayer(val name: String, val at: Long, val isPrayer: Boolean)

internal data class Event(val title: String, val start: Long, val end: Long, val allDay: Boolean, val color: Int)

internal data class Hour(val at: Long, val temp: Int, val icon: String)

/** Reads the JSON the app saves (lib/services/widget_sync.dart). */
internal class Payload(val json: JSONObject) {
    val use24h = json.optBoolean("use24h", false)
    val showSeconds = json.optBoolean("showSeconds", true)
    /** Background opacity, 0-100. */
    val opacity = json.optInt("opacity", DEFAULT_OPACITY).coerceIn(0, 100)

    /** The background colour chosen in the app, or null for each design's own. */
    val background: Int? = json.optString("bg").takeIf { it.startsWith("#") }
        ?.let { runCatching { Color.parseColor(it) }.getOrNull() }

    /**
     * Dark text on a colour lighter than about 21% luminance, where it has
     * more contrast than light text; light text otherwise.
     */
    val tone: Tone = when {
        background == null -> Tone.AUTO
        Color.luminance(background) > 0.21f -> Tone.ON_LIGHT
        else -> Tone.ON_DARK
    }
    val showHijri = json.optBoolean("showHijri", false)
    val unit = "°" + json.optString("unit", "C")
    val calendarAllowed = json.optBoolean("calendarAllowed", false)

    private val days: List<JSONObject>
    private val todayIndex: Int

    init {
        val arr = json.optJSONArray("days") ?: JSONArray()
        days = (0 until arr.length()).map { arr.getJSONObject(it) }
        val key = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        todayIndex = days.indexOfFirst { it.optString("key") == key }
    }

    val today: JSONObject? get() = days.getOrNull(todayIndex)
    val tomorrow: JSONObject? get() = if (todayIndex >= 0) days.getOrNull(todayIndex + 1) else null

    /** Today's events that have not ended yet. */
    fun eventsLeftToday(now: Long): List<Event> =
        today?.let { parseEvents(it) }?.filter { it.allDay || it.end > now } ?: emptyList()

    /**
     * The coming week's events still to come, grouped under their day's
     * label ("Today", "Tomorrow", "Sat 19 Dec"). Events from a day that has
     * passed since the app last saved them, but are still under way, move
     * under today.
     */
    fun upcoming(now: Long): List<Pair<String, List<Event>>> {
        val arr = json.optJSONArray("upcoming")
            ?: return eventsLeftToday(now).let { if (it.isEmpty()) emptyList() else listOf("Today" to it) }
        val todayKey = dayKey(now)
        val startOfToday = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(todayKey)!!.time
        val groups = sortedMapOf<String, MutableList<Event>>()
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            val e = parseEvent(o)
            val over = if (e.allDay) e.end > e.start && e.end <= startOfToday else e.end <= now
            if (over) continue
            val day = o.optString("day").let { if (it < todayKey) todayKey else it }
            groups.getOrPut(day) { mutableListOf() }.add(e)
        }
        return groups.map { (day, events) -> dayLabel(day, todayKey) to events }
    }

    /** The coming hours of the forecast, starting with the current one. */
    fun hoursFrom(now: Long): List<Hour> {
        val arr = json.optJSONArray("hours") ?: return emptyList()
        return (0 until arr.length()).map {
            val h = arr.getJSONObject(it)
            Hour(h.optLong("at"), h.optInt("temp"), h.optString("icon"))
        }.filter { it.at + 3_600_000 > now }
    }

    companion object {
        fun load(data: SharedPreferences): Payload? = try {
            data.getString("payload", null)?.let { Payload(JSONObject(it)) }
        } catch (e: Exception) {
            null
        }

        fun parsePrayers(day: JSONObject): List<Prayer> {
            val arr = day.optJSONArray("prayers") ?: return emptyList()
            return (0 until arr.length()).map {
                val p = arr.getJSONObject(it)
                Prayer(p.optString("name"), p.optLong("at"), p.optBoolean("prayer", true))
            }
        }

        fun parseEvents(day: JSONObject): List<Event> {
            val arr = day.optJSONArray("events") ?: return emptyList()
            return (0 until arr.length()).map { parseEvent(arr.getJSONObject(it)) }
        }

        fun parseEvent(e: JSONObject): Event {
            val color = try {
                Color.parseColor(e.optString("color", "#5B8DEF"))
            } catch (ex: IllegalArgumentException) {
                Color.parseColor("#5B8DEF")
            }
            return Event(e.optString("title"), e.optLong("start"), e.optLong("end"), e.optBoolean("allDay"), color)
        }

        fun dayKey(ms: Long): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(ms))

        /** "Today", "Tomorrow", or e.g. "Sat 19 Dec" for a yyyy-MM-dd key. */
        fun dayLabel(key: String, todayKey: String): String {
            val f = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val day = f.parse(key) ?: return key
            val today = f.parse(todayKey) ?: return key
            val diff = Math.round((day.time - today.time) / 86_400_000.0)
            return when (diff) {
                0L -> "Today"
                1L -> "Tomorrow"
                else -> SimpleDateFormat("EEE d MMM", Locale.getDefault()).format(day)
            }
        }
    }
}

/** A prayer time for the small cells: "7:42" with a smaller " AM" after it. */
internal fun prayerCellTime(ms: Long, use24h: Boolean): CharSequence {
    if (use24h) return formatTime(ms, true)
    val time = formatTime(ms, false, withAmPm = false)
    val text = SpannableString("$time ${amPm(ms)}")
    text.setSpan(RelativeSizeSpan(0.6f), time.length, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    return text
}

internal fun formatTime(ms: Long, use24h: Boolean, withAmPm: Boolean = true): String {
    if (use24h) return SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(ms))
    val time = SimpleDateFormat("h:mm", Locale.getDefault()).format(Date(ms))
    return if (withAmPm) "$time ${amPm(ms)}" else time
}

/** "AM" or "PM", always written that way (some locales write "a.m."). */
internal fun amPm(ms: Long): String =
    if (Calendar.getInstance().apply { timeInMillis = ms }.get(Calendar.HOUR_OF_DAY) < 12) "AM" else "PM"

/** Background opacity when the app hasn't saved one yet, in percent. */
internal const val DEFAULT_OPACITY = 90

/** Opens the app on one tab: myday://home, weather, prayer or calendar. */
internal fun openTab(context: Context, tab: String, mutable: Boolean = false): PendingIntent {
    val intent = Intent(context, MainActivity::class.java).apply {
        action = "es.antonborri.home_widget.action.LAUNCH" // read by home_widget in the app
        data = Uri.parse("myday://$tab")
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    val mutability = when {
        !mutable -> PendingIntent.FLAG_IMMUTABLE
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> PendingIntent.FLAG_MUTABLE
        else -> 0
    }
    return PendingIntent.getActivity(
        context,
        tab.hashCode() + if (mutable) 1 else 0,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or mutability,
    )
}

/**
 * Fills a widget layout. The clock and date are TextClocks and the countdown
 * a Chronometer, so they tick on their own. The app schedules a redraw at
 * each prayer time, 30 minutes before each, at each event's start and end,
 * and at midnight.
 */
private object WidgetRenderer {
    private val prayerCells = intArrayOf(R.id.prayer_0, R.id.prayer_1, R.id.prayer_2, R.id.prayer_3, R.id.prayer_4)
    private val prayerNames = intArrayOf(R.id.prayer_name_0, R.id.prayer_name_1, R.id.prayer_name_2, R.id.prayer_name_3, R.id.prayer_name_4)
    private val prayerTimes = intArrayOf(R.id.prayer_time_0, R.id.prayer_time_1, R.id.prayer_time_2, R.id.prayer_time_3, R.id.prayer_time_4)
    private val hourCells = intArrayOf(R.id.hour_0, R.id.hour_1, R.id.hour_2, R.id.hour_3, R.id.hour_4, R.id.hour_5)
    private val hourTimes = intArrayOf(R.id.hour_time_0, R.id.hour_time_1, R.id.hour_time_2, R.id.hour_time_3, R.id.hour_time_4, R.id.hour_time_5)
    private val hourIcons = intArrayOf(R.id.hour_icon_0, R.id.hour_icon_1, R.id.hour_icon_2, R.id.hour_icon_3, R.id.hour_icon_4, R.id.hour_icon_5)
    private val hourTemps = intArrayOf(R.id.hour_temp_0, R.id.hour_temp_1, R.id.hour_temp_2, R.id.hour_temp_3, R.id.hour_temp_4, R.id.hour_temp_5)

    /** The next prayer counts down only in its last 30 minutes. */
    private const val COUNTDOWN_MS = 30 * 60 * 1000L

    // Classic, by height (dp at font scale 1): time, weather and prayers
    // always show; today's events from this height.
    private const val CLASSIC_EVENTS_DP = 200
    private const val CLASSIC_FULL_DATE_DP = 340

    // Prayers & events: the prayer times always show; the events from this height.
    private const val PLAN_EVENTS_DP = 150

    fun render(context: Context, views: RemoteViews, style: WidgetStyle, widgetId: Int, prefs: SharedPreferences, heightDp: Int, widthDp: Int = 360) {
        // Taps: each part opens its own tab.
        views.setOnClickPendingIntent(R.id.widget_root, openTab(context, style.homeTab))
        views.setOnClickPendingIntent(R.id.area_clock, openTab(context, "home"))
        for (id in intArrayOf(R.id.area_weather, R.id.area_hours)) {
            views.setOnClickPendingIntent(id, openTab(context, "weather"))
        }
        views.setOnClickPendingIntent(R.id.area_prayers, openTab(context, "prayer"))
        views.setOnClickPendingIntent(R.id.area_next, openTab(context, "prayer"))
        views.setOnClickPendingIntent(R.id.area_events, openTab(context, "calendar"))

        val p = Payload.load(prefs)
        val use24h = p?.use24h ?: false
        val clock = if (use24h) "HH:mm" else "h:mm"
        views.setCharSequence(R.id.time, "setFormat12Hour", clock)
        views.setCharSequence(R.id.time, "setFormat24Hour", clock)
        views.setViewVisibility(R.id.ampm, if (use24h) View.GONE else View.VISIBLE)
        views.setTextViewText(R.id.ampm, amPm(System.currentTimeMillis()))
        // The background is an ImageView under the content, so its alpha and
        // colour can change. A colour filter of 0 leaves the design's own.
        views.setInt(R.id.widget_bg, "setImageAlpha", Math.round((p?.opacity ?: DEFAULT_OPACITY) * 2.55f))
        views.setInt(R.id.widget_bg, "setColorFilter", p?.background?.let { it or 0xFF000000.toInt() } ?: 0)
        views.setViewVisibility(R.id.seconds, if (p?.showSeconds != false) View.VISIBLE else View.GONE)

        if (style == WidgetStyle.CLASSIC || style == WidgetStyle.TOP) {
            val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
            // On narrow widgets the date drops to "Thu, 17 December".
            val dateFormat = if (widthDp < CLASSIC_FULL_DATE_DP * scale) "EEE, d MMMM" else "EEEE, d MMMM"
            views.setCharSequence(R.id.date, "setFormat12Hour", dateFormat)
            views.setCharSequence(R.id.date, "setFormat24Hour", dateFormat)
            val events = if (heightDp >= CLASSIC_EVENTS_DP * scale) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.area_events, events)
            views.setViewVisibility(R.id.events_line, events)
        }
        if (style == WidgetStyle.PLAN) {
            val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
            val events = if (heightDp >= PLAN_EVENTS_DP * scale) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.area_events, events)
            views.setViewVisibility(R.id.events_line, events)
        }

        if (p == null) {
            views.setTextViewText(R.id.temp, "")
            views.setTextViewText(R.id.weather_desc, "Open My Day to set up")
            views.setTextViewText(R.id.next_label, "Open My Day to set up")
            for (cell in prayerCells) views.setViewVisibility(cell, View.INVISIBLE)
            return
        }

        val now = System.currentTimeMillis()
        val today = p.today
        val tomorrow = p.tomorrow

        val narrow = widthDp < CLASSIC_FULL_DATE_DP * context.resources.configuration.fontScale.coerceAtLeast(1f)
        renderWeather(views, p, today, now, narrow)
        views.setTextViewText(R.id.place, p.json.optString("place").substringBefore(","))
        views.setViewVisibility(R.id.hijri, if (p.showHijri) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.hijri, today?.optString("hijriShort") ?: "")

        renderPrayers(context, views, style, p, today, tomorrow, now, narrow)

        if (style.rowLayout != null) renderEvents(context, views, style, widgetId, p, now)
    }

    /**
     * A weather icon. The cloud icons are drawn in the text colour of the
     * phone's mode, so with a chosen background they are tinted to match the
     * text; the sun and moon keep their amber.
     */
    private fun setIcon(views: RemoteViews, id: Int, key: String, p: Payload) {
        views.setImageViewResource(id, iconFor(key))
        val tint = when (p.tone) {
            Tone.AUTO -> 0
            Tone.ON_DARK -> if (key == "sun" || key == "moon") 0 else 0xFFFFF4E0.toInt()
            Tone.ON_LIGHT -> if (key == "sun" || key == "moon") 0 else 0xFF16213E.toInt()
        }
        views.setInt(id, "setColorFilter", tint)
    }

    private fun renderWeather(views: RemoteViews, p: Payload, today: JSONObject?, now: Long, narrow: Boolean) {
        val weather = p.json.optJSONObject("weather")
        if (weather == null) {
            views.setTextViewText(R.id.temp, "")
            views.setTextViewText(R.id.hilo, "")
            views.setTextViewText(R.id.feels_short, "")
            views.setTextViewText(R.id.feels_long, "")
            views.setTextViewText(R.id.desc_hilo, "No weather yet")
            views.setTextViewText(R.id.weather_desc, "No weather yet")
            return
        }
        val unit = p.unit
        setIcon(views, R.id.weather_icon, weather.optString("icon"), p)
        views.setTextViewText(R.id.temp, "${weather.optInt("temp")}$unit")
        val feels = if (weather.has("feels")) "Feels like ${weather.optInt("feels")}$unit" else ""
        views.setTextViewText(R.id.feels_short, if (weather.has("feels")) "Feels ${weather.optInt("feels")}°" else "")
        views.setTextViewText(
            R.id.weather_desc,
            listOf(weather.optString("desc"), feels).filter { it.isNotEmpty() }.joinToString(" · "),
        )
        val hasHiLo = today != null && !today.isNull("hi") && !today.isNull("lo")
        views.setTextViewText(R.id.hilo, if (hasHiLo) "H ${today!!.optInt("hi")}° · L ${today.optInt("lo")}°" else "")
        // Classic, as on the Home tab: "Feels like -17°C", "Clear · H -1° L -14°".
        // Narrow widgets leave out the condition; the icon shows it.
        views.setTextViewText(R.id.feels_long, feels)
        views.setTextViewText(
            R.id.desc_hilo,
            listOfNotNull(
                if (narrow) null else weather.optString("desc").ifEmpty { null },
                if (hasHiLo) "H ${today!!.optInt("hi")}° L ${today.optInt("lo")}°" else null,
            ).joinToString(" · "),
        )

        // Forecast design: the coming hours.
        val hours = p.hoursFrom(now)
        for (i in hourCells.indices) {
            val h = hours.getOrNull(i)
            if (h == null) {
                views.setViewVisibility(hourCells[i], View.INVISIBLE)
                continue
            }
            views.setViewVisibility(hourCells[i], View.VISIBLE)
            views.setTextViewText(
                hourTimes[i],
                if (i == 0) "Now" else if (p.use24h) formatTime(h.at, true) else "${SimpleDateFormat("h", Locale.getDefault()).format(Date(h.at))} ${amPm(h.at)}",
            )
            setIcon(views, hourIcons[i], h.icon, p)
            views.setTextViewText(hourTemps[i], "${h.temp}°")
        }
    }

    private fun renderPrayers(
        context: Context,
        views: RemoteViews,
        style: WidgetStyle,
        p: Payload,
        today: JSONObject?,
        tomorrow: JSONObject?,
        now: Long,
        narrow: Boolean,
    ) {
        val prayers = today?.let { Payload.parsePrayers(it) } ?: emptyList()
        val started = prayers.lastOrNull { it.at <= now }
        val current = started?.takeIf { it.isPrayer }
        val next = prayers.firstOrNull { it.isPrayer && it.at > now }
            ?: tomorrow?.let { Payload.parsePrayers(it).firstOrNull { x -> x.isPrayer } }

        val palette = Palette(context, p.tone)
        val fg = palette.fg
        val muted = palette.muted
        val onAccent = palette.onAccent
        val five = prayers.filter { it.isPrayer }
        for (i in prayerCells.indices) {
            val pr = five.getOrNull(i)
            if (pr == null) {
                views.setViewVisibility(prayerCells[i], View.INVISIBLE)
                continue
            }
            val on = pr.name == current?.name
            views.setViewVisibility(prayerCells[i], View.VISIBLE)
            views.setInt(prayerCells[i], "setBackgroundResource", if (on) R.drawable.widget_pill else 0)
            views.setTextViewText(prayerNames[i], pr.name)
            views.setTextColor(prayerNames[i], if (on) onAccent else muted)
            views.setTextViewText(prayerTimes[i], prayerCellTime(pr.at, p.use24h))
            // With AM/PM the times need a little more room on narrow widgets.
            views.setTextViewTextSize(prayerTimes[i], TypedValue.COMPLEX_UNIT_SP, if (narrow && !p.use24h) 13f else 15f)
            views.setTextColor(prayerTimes[i], if (on) onAccent else fg)
        }

        views.setTextViewText(R.id.current_label, current?.let { "${it.name} now" } ?: "")
        views.setViewVisibility(R.id.current_label, if (current != null) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.next_caption, "Next prayer")

        // "Fajr at 7:42 AM", or in the last 30 minutes "Fajr in" + countdown.
        if (next == null) {
            views.setTextViewText(R.id.next_label, "")
            views.setTextViewText(R.id.next_name, "")
            views.setViewVisibility(R.id.next_timer, View.GONE)
            return
        }
        views.setTextViewText(R.id.next_name, next.name)
        val prefix = if (style.nextNameApart) "" else "${next.name} "
        val left = next.at - now
        val counting = left <= COUNTDOWN_MS
        // The countdown always ticks with seconds; "Show seconds" is for the clock only.
        val live = counting && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N
        when {
            live -> {
                views.setTextViewText(R.id.next_label, "${prefix}in")
                views.setChronometer(R.id.next_timer, SystemClock.elapsedRealtime() + left, null, true)
                views.setChronometerCountDown(R.id.next_timer, true)
            }
            counting -> {
                // Android 6 and older: no countdown Chronometer, so whole minutes.
                val minutes = ceil(left / 60_000.0).toInt().coerceAtLeast(1)
                views.setTextViewText(R.id.next_label, "${prefix}in $minutes min")
            }
            else -> views.setTextViewText(R.id.next_label, "${prefix}at ${formatTime(next.at, p.use24h)}")
        }
        views.setViewVisibility(R.id.next_timer, if (live) View.VISIBLE else View.GONE)

        // Prayer design: how far through the current prayer time we are.
        if (style == WidgetStyle.PRAYER) {
            val start = started?.at ?: (next.at - 6 * 3_600_000L)
            val span = (next.at - start).coerceAtLeast(1)
            views.setProgressBar(R.id.progress, 1000, (((now - start) * 1000) / span).toInt().coerceIn(0, 1000), false)
        }
    }

    private fun renderEvents(context: Context, views: RemoteViews, style: WidgetStyle, widgetId: Int, p: Payload, now: Long) {
        val count = p.upcoming(now).sumOf { it.second.size }
        views.setTextViewText(
            R.id.events_header,
            if (count == 0) "Upcoming" else "Upcoming · $count ${if (count == 1) "event" else "events"}",
        )
        val adapter = Intent(context, EventsWidgetService::class.java).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            putExtra(EventsWidgetService.EXTRA_STYLE, style.name)
            data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
        }
        @Suppress("DEPRECATION")
        views.setRemoteAdapter(R.id.events_list, adapter)
        views.setEmptyView(R.id.events_list, R.id.events_empty)
        views.setPendingIntentTemplate(R.id.events_list, openTab(context, "calendar", mutable = true))

        val (title, subtitle) = when {
            !p.calendarAllowed -> "Calendar not connected" to "Open My Day to show your events here"
            else -> "No events this week" to "Nothing on your calendars for the next 7 days"
        }
        views.setTextViewText(R.id.empty_title, title)
        views.setTextViewText(R.id.empty_subtitle, subtitle)
    }
}

internal fun iconFor(key: String): Int = when (key) {
    "sun" -> R.drawable.ic_w_sun
    "moon" -> R.drawable.ic_w_moon
    "rain" -> R.drawable.ic_w_rain
    "snow" -> R.drawable.ic_w_snow
    "storm" -> R.drawable.ic_w_storm
    "fog" -> R.drawable.ic_w_fog
    else -> R.drawable.ic_w_cloud
}

/** Supplies the rows of the events lists (Classic and Agenda designs). */
class EventsWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val style = runCatching { WidgetStyle.valueOf(intent.getStringExtra(EXTRA_STYLE) ?: "") }
            .getOrDefault(WidgetStyle.CLASSIC)
        return EventsFactory(applicationContext, style)
    }

    companion object {
        const val EXTRA_STYLE = "app.myday.style"
    }
}

private class EventsFactory(private val context: Context, private val style: WidgetStyle) :
    RemoteViewsService.RemoteViewsFactory {
    /** A day's heading ("Tomorrow") or an event under it. */
    private sealed interface Row
    private data class DayRow(val label: String) : Row
    private data class EventRow(val event: Event) : Row

    private var rows: List<Row> = emptyList()
    private var use24h = false
    private var tone = Tone.AUTO
    private var palette = Palette(context, Tone.AUTO)

    override fun onCreate() {}

    override fun onDataSetChanged() {
        val p = Payload.load(HomeWidgetPlugin.getData(context))
        use24h = p?.use24h ?: false
        tone = p?.tone ?: Tone.AUTO
        palette = Palette(context, tone)
        val days = if (p?.calendarAllowed == true) p.upcoming(System.currentTimeMillis()) else emptyList()
        rows = days.flatMap { (label, events) -> listOf<Row>(DayRow(label)) + events.map { EventRow(it) } }
    }

    override fun onDestroy() {}

    override fun getCount(): Int = rows.size

    override fun getViewAt(position: Int): RemoteViews {
        return when (val row = rows.getOrNull(position)) {
            is DayRow -> RemoteViews(context.packageName, DAY_HEADER.of(tone)).apply {
                setTextViewText(R.id.day_label, row.label)
                setTextColor(R.id.day_label, if (row.label == "Today") palette.accentText else palette.fg)
                setOnClickFillInIntent(R.id.day_row, Intent())
            }
            is EventRow -> eventView(row.event)
            null -> RemoteViews(context.packageName, rowLayout())
        }
    }

    private fun eventView(e: Event): RemoteViews {
        val views = RemoteViews(context.packageName, rowLayout())
        val now = System.currentTimeMillis()
        val live = !e.allDay && e.start <= now
        views.setInt(R.id.event_dot, "setColorFilter", e.color)
        // Both list designs show the title over when it is, as the app does.
        val time = when {
            e.allDay -> "All day"
            live -> "Now · until ${formatTime(e.end, use24h)}"
            else -> "${formatTime(e.start, use24h)} – ${formatTime(e.end, use24h)}"
        }
        views.setTextViewText(R.id.event_time, time)
        views.setTextColor(R.id.event_time, if (live) palette.accentText else palette.muted)
        views.setTextViewText(R.id.event_title, e.title)
        views.setOnClickFillInIntent(R.id.event_row, Intent())
        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    private fun rowLayout(): Int = (style.rowLayout ?: EVENT_ROWS).of(tone)

    // A day heading and an event row, in each of the three tones.
    override fun getViewTypeCount(): Int = 6

    override fun getItemId(position: Int): Long = position.toLong()

    override fun hasStableIds(): Boolean = false
}
