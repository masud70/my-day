package app.myday.my_day

import android.app.AppOpsManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Adds "Add to home screen" for the widget designs.
 *
 * Android's own pin request works on most phones, but MIUI (Xiaomi, Redmi,
 * POCO) drops it silently unless the app has MIUI's "Home screen shortcuts"
 * permission. That permission can be read (it is app op 10017) but only the
 * person can grant it, so the app checks first and sends them to the right
 * page when it is off.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.myday/pin").setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> result.success(pinState())
                "request" -> result.success(requestPin(call.argument<String>("provider")!!))
                "openPermissions" -> {
                    openPermissions()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private val isMiui: Boolean
        get() = Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true) || !systemProperty("ro.miui.ui.version.name").isNullOrEmpty()

    /** "ok", "blocked" (MIUI permission off) or "unsupported" (launcher can't). */
    private fun pinState(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return "unsupported"
        if (!AppWidgetManager.getInstance(this).isRequestPinAppWidgetSupported) return "unsupported"
        if (isMiui && miuiShortcutsAllowed() == false) return "blocked"
        return "ok"
    }

    /** MIUI app op 10017, "Home screen shortcuts". Null if it can't be read. */
    private fun miuiShortcutsAllowed(): Boolean? = try {
        val ops = getSystemService(AppOpsManager::class.java)
        val check = AppOpsManager::class.java.getMethod(
            "checkOpNoThrow", Int::class.javaPrimitiveType, Int::class.javaPrimitiveType, String::class.java,
        )
        (check.invoke(ops, 10017, Process.myUid(), packageName) as Int) == AppOpsManager.MODE_ALLOWED
    } catch (_: Throwable) {
        null
    }

    private fun requestPin(provider: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(this)
        if (!manager.isRequestPinAppWidgetSupported) return false
        // Android draws the new widget itself; the app then schedules its
        // redraws when it sees it (WidgetGalleryScreen).
        return manager.requestPinAppWidget(ComponentName(this, provider), null, null)
    }

    private fun openPermissions() {
        if (isMiui) {
            // MIUI's own permission page lists "Home screen shortcuts".
            val miui = Intent("miui.intent.action.APP_PERM_EDITOR")
                .putExtra("extra_pkgname", packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                startActivity(miui)
                return
            } catch (_: Throwable) {
            }
        }
        startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private fun systemProperty(name: String): String? = try {
        Class.forName("android.os.SystemProperties").getMethod("get", String::class.java)
            .invoke(null, name) as String
    } catch (_: Throwable) {
        null
    }
}
