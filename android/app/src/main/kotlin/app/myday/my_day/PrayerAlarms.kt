package app.myday.my_day

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject
import java.io.File

/**
 * Prayer alarms. The app saves the coming week's alarms (lib/services/
 * alarm_sync.dart) and Android rings them: one exact alarm is set at a time,
 * for the next one, and each sets the one after it when it rings. A reboot,
 * a change of time or time zone, an app update, or the app saving new alarms
 * sets it again.
 */
object PrayerAlarms {
    const val ACTION_RING = "app.myday.alarm.RING"
    const val ACTION_STOP = "app.myday.alarm.STOP"
    const val CHANNEL_ID = "prayer_alarms"
    const val EXTRA_NAME = "name"
    const val EXTRA_AT = "at"
    const val EXTRA_SOUND = "sound"
    const val EXTRA_VIBRATE = "vibrate"
    const val EXTRA_ADHAN = "adhan"
    const val EXTRA_TEST = "test"

    /** An alarm that rings this late (the phone was off) is skipped. */
    private const val MAX_LATE_MS = 10 * 60_000L

    data class Alarm(val at: Long, val name: String, val sound: Boolean, val vibrate: Boolean)

    class Plan(val adhan: Boolean, val alarms: List<Alarm>)

    /** The adhan file the user chose, copied into the app's storage. */
    fun adhanFile(context: Context) = File(context.filesDir, "adhan")

    fun load(context: Context): Plan = try {
        val json = JSONObject(HomeWidgetPlugin.getData(context).getString("alarms", null) ?: "{}")
        val items = json.optJSONArray("items")
        Plan(
            json.optBoolean("adhan", false),
            (0 until (items?.length() ?: 0)).map {
                val a = items!!.getJSONObject(it)
                Alarm(a.getLong("at"), a.getString("name"), a.optBoolean("sound"), a.optBoolean("vibrate"))
            }.sortedBy { it.at },
        )
    } catch (_: Exception) {
        Plan(false, emptyList())
    }

    /** Sets (or clears) the one Android alarm, for the next prayer alarm. */
    fun scheduleNext(context: Context) {
        val manager = context.getSystemService(AlarmManager::class.java) ?: return
        val next = load(context).alarms.firstOrNull { it.at > System.currentTimeMillis() + 1_000 }
        val intent = Intent(context, PrayerAlarmReceiver::class.java).setAction(ACTION_RING)
        if (next != null) {
            intent.putExtra(EXTRA_NAME, next.name).putExtra(EXTRA_AT, next.at)
                .putExtra(EXTRA_SOUND, next.sound).putExtra(EXTRA_VIBRATE, next.vibrate)
        }
        val ring = PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (next == null) {
            manager.cancel(ring)
            return
        }
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
        if (exact) {
            // An alarm clock: exact even in Doze, and shown in the status bar.
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(next.at, openTab(context, "prayer")), ring)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, ring)
        }
    }

    fun ring(context: Context, intent: Intent) {
        val at = intent.getLongExtra(EXTRA_AT, 0)
        if (at == 0L || System.currentTimeMillis() - at > MAX_LATE_MS) return
        val start = Intent(context, AlarmService::class.java)
            .putExtra(EXTRA_NAME, intent.getStringExtra(EXTRA_NAME) ?: "Prayer")
            .putExtra(EXTRA_AT, at)
            .putExtra(EXTRA_SOUND, intent.getBooleanExtra(EXTRA_SOUND, true))
            .putExtra(EXTRA_VIBRATE, intent.getBooleanExtra(EXTRA_VIBRATE, true))
            .putExtra(EXTRA_ADHAN, load(context).adhan)
        startService(context, start)
    }

    /** Plays the alarm sound now, from the app's "Play" button. */
    fun test(context: Context, adhan: Boolean) {
        val start = Intent(context, AlarmService::class.java)
            .putExtra(EXTRA_NAME, "Test")
            .putExtra(EXTRA_AT, System.currentTimeMillis())
            .putExtra(EXTRA_SOUND, true)
            .putExtra(EXTRA_VIBRATE, false)
            .putExtra(EXTRA_ADHAN, adhan)
            .putExtra(EXTRA_TEST, true)
        startService(context, start)
    }

    fun stop(context: Context) {
        context.stopService(Intent(context, AlarmService::class.java))
    }

    private fun startService(context: Context, intent: Intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
        else context.startService(intent)
    }

    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(CHANNEL_ID, "Prayer alarms", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Rings at the prayer times you choose in the Prayer tab"
            // The alarm service plays the sound and vibrates itself.
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }
}

/** Rings an alarm, and sets the next one on every event that needs it. */
class PrayerAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            PrayerAlarms.ACTION_RING -> PrayerAlarms.ring(context, intent)
            PrayerAlarms.ACTION_STOP -> {
                PrayerAlarms.stop(context)
                return
            }
            // Boot, time or time zone change, app update, or the app saving
            // new alarms (home_widget's update broadcast): nothing to ring.
        }
        PrayerAlarms.scheduleNext(context)
    }
}

/**
 * Plays the alarm sound and vibrates, as a foreground service with a
 * notification that has a Stop button. The phone's alarm sound rings for a
 * minute; an adhan plays to its end (at most ten minutes).
 */
class AlarmService : Service() {
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val timeUp = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        val name = intent.getStringExtra(PrayerAlarms.EXTRA_NAME) ?: "Prayer"
        val at = intent.getLongExtra(PrayerAlarms.EXTRA_AT, System.currentTimeMillis())
        val test = intent.getBooleanExtra(PrayerAlarms.EXTRA_TEST, false)
        val sound = intent.getBooleanExtra(PrayerAlarms.EXTRA_SOUND, true)
        val vibrate = intent.getBooleanExtra(PrayerAlarms.EXTRA_VIBRATE, true)
        val adhan = intent.getBooleanExtra(PrayerAlarms.EXTRA_ADHAN, false)

        PrayerAlarms.createChannel(this)
        val notification = notification(name, at, test)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        // A new alarm (or test) replaces one that is still ringing.
        release()
        wakeLock = getSystemService(PowerManager::class.java)
            ?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "MyDay:PrayerAlarm")
            ?.apply { acquire(MAX_MS + 10_000) }

        var limit = RING_MS
        var shake = vibrate
        if (sound) {
            val file = PrayerAlarms.adhanFile(this)
            val playedAdhan = adhan && file.exists() && play(Uri.fromFile(file), loop = false)
            if (playedAdhan) {
                limit = MAX_MS
            } else if (!play(alarmSound(), loop = true)) {
                // No sound could play: vibrate instead, so the alarm still does something.
                shake = true
            }
        }
        if (shake) vibrate(this)
        handler.removeCallbacks(timeUp)
        handler.postDelayed(timeUp, limit)
        return START_NOT_STICKY
    }

    private fun alarmSound(): Uri =
        RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_ALARM)
            ?: Settings.System.DEFAULT_ALARM_ALERT_URI

    /** Plays [uri] on the alarm stream; false if it can't be played. */
    private fun play(uri: Uri, loop: Boolean): Boolean = try {
        player = MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            setDataSource(this@AlarmService, uri)
            isLooping = loop
            setOnCompletionListener { stopSelf() }
            prepare()
            start()
        }
        true
    } catch (_: Exception) {
        player?.release()
        player = null
        false
    }

    private fun vibrate(context: Context) {
        val v = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Vibrator::class.java)
        } ?: return
        vibrator = v
        val pattern = longArrayOf(0, 800, 600)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
            @Suppress("DEPRECATION")
            v.vibrate(VibrationEffect.createWaveform(pattern, 0), attrs)
        } else {
            @Suppress("DEPRECATION")
            v.vibrate(pattern, 0)
        }
    }

    private fun notification(name: String, at: Long, test: Boolean): Notification {
        val use24h = Payload.load(HomeWidgetPlugin.getData(this))?.use24h ?: false
        val stop = PendingIntent.getBroadcast(
            this, 1,
            Intent(this, PrayerAlarmReceiver::class.java).setAction(PrayerAlarms.ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, PrayerAlarms.CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_MAX)
        }
        return builder
            .setSmallIcon(R.drawable.ic_stat_alarm)
            .setContentTitle(if (test) "Testing the alarm sound" else name)
            .setContentText(if (test) "Tap Stop to end it" else "It's time for $name · ${formatTime(at, use24h)}")
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setShowWhen(true)
            .setWhen(at)
            .setContentIntent(openTab(this, "prayer"))
            .setDeleteIntent(stop)
            .addAction(Notification.Action.Builder(null, "Stop", stop).build())
            .build()
    }

    private fun release() {
        player?.let {
            runCatching { it.stop() }
            it.release()
        }
        player = null
        vibrator?.cancel()
        vibrator = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    override fun onDestroy() {
        handler.removeCallbacks(timeUp)
        release()
        super.onDestroy()
    }

    companion object {
        private const val NOTIFICATION_ID = 4210
        private const val RING_MS = 60_000L
        private const val MAX_MS = 10 * 60_000L
    }
}
