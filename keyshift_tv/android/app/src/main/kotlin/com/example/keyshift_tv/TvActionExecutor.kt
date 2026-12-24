package com.example.keyshift_tv

import android.app.PendingIntent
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
            "media_fast_forward" ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, "Fast forward")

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
            "open_settings" -> {
                val intent = Intent(Settings.ACTION_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (launchIntent(context, intent)) "Opened settings" else "FAILED to open settings"
            }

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
}
