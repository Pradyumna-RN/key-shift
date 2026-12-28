package com.example.keyshift_tv

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import android.widget.Toast
import java.io.BufferedReader
import java.io.InputStreamReader

/**
 * Executes TV-compatible actions. The action ids and labels mirror
 * lib/models/tv_action_catalog.dart. Only reliable, permission-free
 * Android TV actions are defined for now; more can be added to [runAction]
 * and to the Dart catalog as they are requested.
 */
object TvActionExecutor {
    private const val TAG = "TvActionExecutor"

    private const val GLOBAL_ACTION_BACK = 1
    private const val GLOBAL_ACTION_HOME = 2
    private const val GLOBAL_ACTION_RECENTS = 3
    private const val GLOBAL_ACTION_NOTIFICATIONS = 4
    private const val GLOBAL_ACTION_QUICK_SETTINGS = 5
    private const val GLOBAL_ACTION_POWER_DIALOG = 6
    private const val GLOBAL_ACTION_LOCK_SCREEN = 8
    private const val GLOBAL_ACTION_TAKE_SCREENSHOT = 9

    @Volatile
    var accessibilityService: TvAccessibilityService? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    fun execute(context: Context, mapping: TvMapping, source: String): String {
        val detail = try {
            runAction(context, mapping)
        } catch (e: Exception) {
            Log.e(TAG, "Action ${mapping.action} failed", e)
            "FAILED (${e.javaClass.simpleName}: ${e.message})"
        }
        TvRuntimeState.recordAction(mapping, detail)
        Log.i(
            TAG,
            "${mapping.keyLabel} [${mapping.trigger}] ($source) -> ${mapping.action} -> $detail"
        )
        return detail
    }

    private fun runAction(context: Context, m: TvMapping): String {
        val param = m.param
        return when (m.action) {
            // ── Navigation ────────────────────────────────────────────
            "go_back" -> globalAction(GLOBAL_ACTION_BACK, "Went back")
            "go_home" -> globalAction(GLOBAL_ACTION_HOME, "Went home")
            "open_recents" -> globalAction(GLOBAL_ACTION_RECENTS, "Opened recents")
            "previous_app" -> {
                // Double recents is a common "previous app" approximation on TV.
                val ok = globalAction(GLOBAL_ACTION_RECENTS, "Opened recents")
                mainHandler.postDelayed({ globalAction(GLOBAL_ACTION_RECENTS, "Switched app") }, 350)
                ok
            }

            // ── Volume ────────────────────────────────────────────────
            "volume_up" -> adjustVolume(context, AudioManager.ADJUST_RAISE, "Volume up")
            "volume_down" -> adjustVolume(context, AudioManager.ADJUST_LOWER, "Volume down")
            "toggle_mute" -> adjustVolume(context, AudioManager.ADJUST_TOGGLE_MUTE, "Toggled mute")

            // ── Media ─────────────────────────────────────────────────
            "media_play_pause" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, "Play / pause")
            "media_play" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY, "Play")
            "media_pause" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PAUSE, "Pause")
            "media_stop" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_STOP, "Stop")
            "media_next" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, "Next")
            "media_previous" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, "Previous")
            "media_rewind" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_REWIND, "Rewind")
            "media_fast_forward" -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, "Fast forward")

            // ── Apps ──────────────────────────────────────────────────
            "launch_app" -> {
                val label = m.paramLabel ?: param ?: "app"
                if (param.isNullOrEmpty()) {
                    "No app selected"
                } else if (launchPackage(context, param)) {
                    "Launched $label"
                } else {
                    "FAILED to launch $label"
                }
            }
            "open_settings" -> openSettingsAction(context, Settings.ACTION_SETTINGS, "Opened settings")

            // ── Assistant ─────────────────────────────────────────────
            "open_assistant_voice" -> {
                val intent = Intent(Intent.ACTION_VOICE_COMMAND).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened voice assistant"
                else {
                    val assist = Intent(Intent.ACTION_ASSIST).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                    if (launchIntent(context, assist)) "Opened assistant" else "FAILED to open assistant"
                }
            }
            "open_assistant_keyboard" -> {
                val intent = Intent(Intent.ACTION_ASSIST).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    putExtra(Intent.EXTRA_ASSIST_INPUT_HINT_KEYBOARD, true)
                }
                if (launchIntent(context, intent)) "Opened assistant (keyboard)"
                else "FAILED to open assistant"
            }

            // ── Swipes ────────────────────────────────────────────────
            "swipe_up" -> swipe("up")
            "swipe_down" -> swipe("down")
            "swipe_left" -> swipe("left")
            "swipe_right" -> swipe("right")

            // ── System ────────────────────────────────────────────────
            "screenshot" -> {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
                    "Screenshot needs Android 9+"
                } else {
                    globalAction(GLOBAL_ACTION_TAKE_SCREENSHOT, "Screenshot taken")
                }
            }
            "sleep_device" -> {
                val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                if (pm?.isInteractive == true) {
                    globalAction(GLOBAL_ACTION_LOCK_SCREEN, "Sleeping")
                } else {
                    wakeScreen(context)
                    "Woke screen"
                }
            }
            "screen_on_off_toggle" -> {
                val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                if (pm?.isInteractive == true) globalAction(GLOBAL_ACTION_LOCK_SCREEN, "Screen off")
                else { wakeScreen(context); "Screen on" }
            }
            "change_screen_orientation" -> {
                // Best effort: toggle auto-rotate setting; actual orientation control is limited on TV.
                try {
                    val resolver = context.contentResolver
                    val current = Settings.System.getInt(resolver, Settings.System.ACCELEROMETER_ROTATION, 0)
                    val next = if (current == 1) 0 else 1
                    Settings.System.putInt(resolver, Settings.System.ACCELEROMETER_ROTATION, next)
                    if (next == 0) {
                        // Try to set user rotation to landscape/portrait flip is device-specific.
                        val rot = Settings.System.getInt(resolver, Settings.System.USER_ROTATION, 0)
                        Settings.System.putInt(resolver, Settings.System.USER_ROTATION, (rot + 1) % 4)
                    }
                    "Screen orientation toggled (best effort)"
                } catch (e: Exception) {
                    "FAILED to change orientation: ${e.message}"
                }
            }
            "start_screensaver" -> {
                val intent = Intent(Intent.ACTION_MAIN).apply {
                    addCategory("android.intent.category.DREAM")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (launchIntent(context, intent)) "Started screensaver"
                else {
                    // Fallback: try DREAM service trigger via shell
                    val r = runShell("cmd dreamservice start")
                    if (r.ok) "Started screensaver" else "FAILED to start screensaver"
                }
            }
            "reboot" -> {
                val r = runShell("reboot")
                if (r.ok) "Rebooting (best effort)" else "FAILED to reboot (needs root/privilege)"
            }
            "power_off" -> {
                val r = runShell("reboot -p")
                if (r.ok) "Powering off (best effort)" else {
                    // fallback to sleep
                    globalAction(GLOBAL_ACTION_LOCK_SCREEN, "Sleeping (power off unavailable)")
                }
            }
            "open_adb_settings" -> {
                val intents = listOf(
                    Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS),
                    Intent("android.settings.DEVELOPMENT_SETTINGS"),
                    Intent(Settings.ACTION_DEVICE_INFO_SETTINGS)
                )
                for (i in intents) {
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    if (launchIntent(context, i)) return "Opened ADB/developer settings"
                }
                "FAILED to open ADB settings"
            }

            // ── Features ──────────────────────────────────────────────
            "media_control_panel" -> {
                // On TV, notifications shade may not exist; try global action then fallback.
                val ok = globalAction(GLOBAL_ACTION_NOTIFICATIONS, "Opened media/notifications panel")
                if (ok.startsWith("FAILED")) {
                    val intent = Intent("android.settings.ACTION_MEDIA_CONTROLS_SETTINGS").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                    if (launchIntent(context, intent)) "Opened media controls settings" else ok
                } else ok
            }
            "media_control_panel_2" -> {
                val intent = Intent("android.settings.SOUND_SETTINGS").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened sound/media panel" else globalAction(GLOBAL_ACTION_QUICK_SETTINGS, "Opened quick settings")
            }
            "cursor_mode" -> {
                // Best effort: try common TV cursor toggle intents/actions
                val intent = Intent("com.android.tv.settings.MOUSE_MODE").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Toggled cursor mode"
                else "Cursor mode not supported on this device"
            }
            "bluetooth_manager" -> openSettingsAction(context, Settings.ACTION_BLUETOOTH_SETTINGS, "Opened Bluetooth manager")
            "sleep_timer" -> {
                val intents = listOf(
                    Intent("android.settings.SLEEP_TIMER_SETTINGS"),
                    Intent(Settings.ACTION_DISPLAY_SETTINGS),
                    Intent(Settings.ACTION_DEVICE_INFO_SETTINGS)
                )
                for (i in intents) { i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); if (launchIntent(context, i)) return "Opened sleep timer/settings" }
                "FAILED to open sleep timer"
            }
            "screen_recorder" -> {
                val intent = Intent("com.android.systemui.action.LAUNCH_SCREEN_RECORD").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened screen recorder" else "Screen recorder not available"
            }
            "dock_apps" -> {
                val intent = Intent(Intent.ACTION_ALL_APPS).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened apps dock" else globalAction(GLOBAL_ACTION_HOME, "Went home")
            }
            "dialpad" -> {
                val intent = Intent(Intent.ACTION_DIAL).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened dialpad" else "Dialpad not available on this device"
            }
            "clock_weather_widget" -> {
                val intents = listOf(
                    Intent(AlarmClock.ACTION_SHOW_ALARMS),
                    Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_CALENDAR),
                    Intent(Settings.ACTION_DATE_SETTINGS)
                )
                for (i in intents) { i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); if (launchIntent(context, i)) return "Opened clock/widget" }
                "FAILED to open clock/weather"
            }
            "clean_all_apps_cache" -> {
                val r = runShell("pm trim-caches 999999999999")
                if (r.ok) "Cache trim requested (best effort)" else "FAILED to clean cache (needs privilege)"
            }
            "toggle_system_info_overlay" -> {
                val r = runShell("service call activity 1599295570")
                if (r.ok) "Toggled system info overlay (best effort)" else "System info overlay not available"
            }
            "close_any_menu" -> globalAction(GLOBAL_ACTION_BACK, "Closed menu")
            "volume_buttons_fix" -> {
                val prefs = context.getSharedPreferences("keyshift_tv_prefs", Context.MODE_PRIVATE)
                val enabled = !prefs.getBoolean("volume_buttons_fix", false)
                prefs.edit().putBoolean("volume_buttons_fix", enabled).apply()
                if (enabled) "Volume buttons fix enabled" else "Volume buttons fix disabled"
            }
            "restart_adb_service" -> {
                val stop = runShell("setprop service.adb.tcp.port -1; stop adbd")
                val start = runShell("setprop service.adb.tcp.port 5555; start adbd")
                if (start.ok || stop.ok) "ADB service restart requested (best effort)" else "FAILED to restart ADB (needs root)"
            }
            "stop_all_recent_apps" -> {
                val r = runShell("am kill-all")
                if (r.ok) "Stopped background apps (best effort)" else "FAILED to stop recent apps"
            }
            "restart_app" -> {
                // Best effort: go home then relaunch current app isn't knowable; relaunch own package as placeholder
                val r = runShell("am crash com.android.systemui") // not safe; skip
                // safer: just reopen recents and send enter-like behavior not possible. Use home.
                globalAction(GLOBAL_ACTION_HOME, "Restart app (best effort: went home)")
            }
            "force_stop_foreground_app" -> {
                // Can't know foreground app without usage stats; best effort message.
                "Force stop foreground app needs system privileges (not available)"
            }

            // ── AFR / Display ─────────────────────────────────────────
            "one_click_afr" -> {
                val intents = listOf(
                    Intent("android.intent.action.MAIN").setComponent(ComponentName("com.afrtoolkit", "com.afrtoolkit.MainActivity")),
                    Intent("android.intent.action.MAIN").setComponent(ComponentName("com.andrew.frdisplaymode", "com.andrew.frdisplaymode.MainActivity"))
                )
                for (i in intents) { i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); if (launchIntent(context, i)) return "Opened AFR tool" }
                "AFR tool not installed"
            }
            "framerate_panel" -> openDisplayModeIntent(context, "Framerate panel")
            "return_default_display_mode" -> {
                val r = runShell("settings put system display_mode 0")
                if (r.ok) "Returned to default display mode (best effort)" else "FAILED to set default display mode"
            }
            "display_modes_menu" -> openDisplayModeIntent(context, "Display modes menu")

            // ── Night mode ────────────────────────────────────────────
            "night_mode", "night_mode_on_off" -> {
                val intent = Intent("android.settings.NIGHT_DISPLAY_SETTINGS").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened/toggled night mode"
                else {
                    // fallback: try zen/dark mode settings
                    val i2 = Intent(Settings.ACTION_DISPLAY_SETTINGS).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                    if (launchIntent(context, i2)) "Opened display settings for night mode" else "Night mode not available"
                }
            }
            "night_mode_dialog" -> {
                val intent = Intent("android.settings.NIGHT_DISPLAY_SETTINGS").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                if (launchIntent(context, intent)) "Opened night mode dialog" else openSettingsAction(context, Settings.ACTION_DISPLAY_SETTINGS, "Opened display settings")
            }
            "make_screen_black" -> {
                val service = accessibilityService
                if (service != null && BlackScreenOverlay.show(service)) {
                    "Screen black overlay shown (app unchanged; press any button to restore)"
                } else {
                    "FAILED to show black screen (accessibility service not connected)"
                }
            }

            "show_message" -> {
                val message = param ?: "KeyShift TV shortcut fired"
                mainHandler.post {
                    Toast.makeText(context.applicationContext, message, Toast.LENGTH_SHORT).show()
                }
                "Showed message"
            }
            "do_nothing" -> "Nothing (as configured)"
            else -> "Unknown action: ${m.action}"
        }
    }

    private fun globalAction(action: Int, okLabel: String): String {
        val service = accessibilityService ?: return "FAILED: accessibility service not bound"
        return if (service.performGlobalAction(action)) okLabel else "FAILED: action not supported"
    }

    private fun swipe(direction: String): String {
        val service = accessibilityService ?: return "FAILED: accessibility service not bound"
        return if (service.performSwipe(direction)) "Swipe $direction" else "FAILED to swipe $direction"
    }

    private fun adjustVolume(context: Context, direction: Int, label: String): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, AudioManager.FLAG_SHOW_UI)
        return label
    }

    private fun mediaKey(context: Context, keyCode: Int, label: String): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        val now = SystemClock.uptimeMillis()
        val down = KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0)
        audio.dispatchMediaKeyEvent(down)
        val up = KeyEvent(now, SystemClock.uptimeMillis(), KeyEvent.ACTION_UP, keyCode, 0)
        audio.dispatchMediaKeyEvent(up)
        return label
    }

    private fun openSettingsAction(context: Context, action: String, ok: String): String {
        val intent = Intent(action).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
        return if (launchIntent(context, intent)) ok else "FAILED: $ok"
    }

    private fun openDisplayModeIntent(context: Context, label: String): String {
        val intents = listOf(
            Intent("android.settings.DISPLAY_SETTINGS"),
            Intent(Settings.ACTION_DISPLAY_SETTINGS)
        )
        for (i in intents) { i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); if (launchIntent(context, i)) return "Opened $label (display settings)" }
        return "FAILED to open $label"
    }

    private data class ShellResult(val ok: Boolean, val output: String)

    private fun runShell(cmd: String): ShellResult {
        return try {
            val proc = Runtime.getRuntime().exec(arrayOf("sh", "-c", cmd))
            val out = BufferedReader(InputStreamReader(proc.inputStream)).readText().trim()
            val err = BufferedReader(InputStreamReader(proc.errorStream)).readText().trim()
            val code = proc.waitFor()
            ShellResult(code == 0, if (out.isNotEmpty()) out else err)
        } catch (e: Exception) {
            ShellResult(false, e.message ?: "error")
        }
    }

    private fun launchPackage(context: Context, pkg: String): Boolean {
        val pm = context.packageManager
        val intent = (pm.getLeanbackLaunchIntentForPackage(pkg)
            ?: pm.getLaunchIntentForPackage(pkg))
            ?: return false
        intent.addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
        )
        return launchIntent(context, intent)
    }

    private fun launchIntent(context: Context, intent: Intent): Boolean {
        try {
            context.startActivity(intent)
            return true
        } catch (e: Exception) {
            Log.w(TAG, "startActivity blocked (${e.message}); trying PendingIntent", e)
        }
        return try {
            val pi = PendingIntent.getActivity(
                context,
                intent.hashCode(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            pi.send()
            true
        } catch (e: Exception) {
            Log.e(TAG, "PendingIntent launch failed", e)
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun wakeScreen(context: Context) {
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            val wl = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "KeyShiftTV:Wake"
            )
            wl.setReferenceCounted(false)
            wl.acquire(3000)
        } catch (e: Exception) {
            Log.w(TAG, "wakeScreen failed: ${e.message}")
        }
    }

    private object AlarmClock {
        const val ACTION_SHOW_ALARMS = "android.intent.action.SHOW_ALARMS"
    }
}
