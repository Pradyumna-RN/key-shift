package com.example.power_remapper_app_new

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log

/**
 * Dynamically-registered receiver for ACTION_SCREEN_OFF and ACTION_SCREEN_ON.
 *
 * OriginOS never delivers KEYCODE_POWER to accessibility services, so power
 * chords are inferred from nearby volume key activity plus a screen change:
 *
 *  - SCREEN_OFF: the power press turned the screen off while a volume key was
 *    held/recently pressed. Run the matching Vol + Power shortcut. Actions
 *    that need a visible screen (screenshot, unlock prompts) wake the screen
 *    first; screen-independent actions (flashlight, ringer, media, vibrate…)
 *    run immediately and leave the display off.
 *  - SCREEN_ON: the power press woke the screen while a volume key was still
 *    held (or very recently pressed). Run the matching shortcut with a short
 *    delay: almost immediate for non-UI actions, ~80ms for unlock prompts and
 *    ~450ms for screenshots (display/lockscreen need to settle).
 *
 * Both the accessibility service (power menu window path) and this receiver
 * claim the chord through [PowerButtonAccessibilityService.claimPowerChord]
 * so a single physical gesture never runs twice.
 */
class PowerScreenReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "PowerScreenReceiver"
        // While the screen is off, volume keys may only be delivered to the
        // accessibility key filter as DOWN events; prefer keys still held.
        private const val SCREEN_ON_HELD_VOLUME_MS = 400L
        private const val SCREEN_OFF_RECENT_VOLUME_MS = 900L
        private const val SCREEN_ON_UNLOCK_DELAY_MS = 80L
        private const val SCREEN_ON_SCREENSHOT_DELAY_MS = 450L
        private const val SCREEN_ON_OTHER_DELAY_MS = 40L
        private const val SCREEN_OFF_WAKE_DELAY_MS = 450L
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_SCREEN_OFF && action != Intent.ACTION_SCREEN_ON) return
        if (ShortcutStore.isPaused(context)) return

        val screenWoke = action == Intent.ACTION_SCREEN_ON
        val held = KeyActivityTracker.keysHeld().filter {
            it == TriggerKeys.VOLUME_UP || it == TriggerKeys.VOLUME_DOWN
        }.toSet()
        val volKeys = if (screenWoke) {
            held.ifEmpty { KeyActivityTracker.recentVolumeKeys(SCREEN_ON_HELD_VOLUME_MS) }
        } else {
            KeyActivityTracker.recentVolumeKeys(SCREEN_OFF_RECENT_VOLUME_MS)
        }
        Log.i(TAG, "$action held=$held volKeys=$volKeys")
        if (volKeys.isEmpty()) return

        val shortcut = matchPowerChordShortcut(context, volKeys) ?: return
        val now = SystemClock.uptimeMillis()
        if (!PowerButtonAccessibilityService.claimPowerChord(now)) {
            Log.i(TAG, "$action: chord already claimed, ignoring ${shortcut.name}")
            return
        }

        Log.i(TAG, "Inferred POWER chord from $action: ${shortcut.name} ($volKeys)")
        saveDebugEvent(
            context,
            "android.intent",
            action,
            "Inferred ${shortcut.name}"
        )

        val appContext = context.applicationContext
        if (screenWoke) {
            val delayMs = when {
                ActionExecutor.needsUnlock(shortcut.action) -> SCREEN_ON_UNLOCK_DELAY_MS
                shortcut.action == ShortcutActions.SCREENSHOT -> SCREEN_ON_SCREENSHOT_DELAY_MS
                else -> SCREEN_ON_OTHER_DELAY_MS
            }
            Handler(Looper.getMainLooper()).postDelayed({
                runShortcut(appContext, shortcut, "Power chord (screen woke)")
            }, delayMs)
        } else if (!ActionExecutor.needsVisibleScreen(shortcut.action)) {
            // Screen-independent action: run now, do not wake the display.
            runShortcut(appContext, shortcut, "Power chord (screen off)")
        } else {
            wakeScreen(appContext)
            Handler(Looper.getMainLooper()).postDelayed({
                runShortcut(appContext, shortcut, "Power chord (screen woken)")
            }, SCREEN_OFF_WAKE_DELAY_MS)
        }
    }

    private fun matchPowerChordShortcut(
        context: Context,
        volKeys: Set<String>,
    ): ShortcutConfig? =
        ShortcutStore.getShortcuts(context)
            .filter { it.enabled && it.keys.contains(TriggerKeys.POWER) }
            .filter {
                it.mode == ShortcutModes.SHORT_TOGETHER ||
                    it.mode == ShortcutModes.LONG_TOGETHER
            }
            .filter { (it.keys.toSet() - TriggerKeys.POWER) == volKeys }
            .maxByOrNull { it.keys.size }

    private fun runShortcut(context: Context, shortcut: ShortcutConfig, source: String) {
        if (ShortcutStore.isPaused(context)) return
        ActionExecutor.executeRespectingLock(context, shortcut, source)
    }

    private fun saveDebugEvent(context: Context, pkg: String, cls: String, text: String) {
        context.getSharedPreferences(
            PowerButtonAccessibilityService.DEBUG_PREFS, Context.MODE_PRIVATE
        ).edit()
            .putString("last_event_pkg", pkg)
            .putString("last_event_class", cls)
            .putString("last_event_text", text)
            .apply()
    }

    @Suppress("DEPRECATION")
    private fun wakeScreen(context: Context) {
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                ?: return
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP or
                    PowerManager.ON_AFTER_RELEASE
            } else {
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP
            }
            val wl = pm.newWakeLock(flags, "KeyShift:Wake")
            wl.setReferenceCounted(false)
            wl.acquire(4000)
        } catch (e: Exception) {
            Log.w(TAG, "wakeScreen failed: ${e.message}")
        }
    }
}
