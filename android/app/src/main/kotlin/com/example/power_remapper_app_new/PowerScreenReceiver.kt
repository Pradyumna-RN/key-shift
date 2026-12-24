package com.example.power_remapper_app_new

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log

/**
 * Dynamically-registered receiver for ACTION_SCREEN_OFF and ACTION_SCREEN_ON.
 *
 * OriginOS never delivers KEYCODE_POWER to accessibility services, so POWER
 * gestures are inferred from volume key activity plus a screen change:
 *
 *  - Both keys held (or volume released a hair before power) -> together.
 *  - Volume tapped, then power a little later -> sequence ending in POWER.
 *  - Volume tapped long before power (or plain power) -> ignored.
 *
 * Actions that need a visible screen (screenshot, unlock prompts) are woken
 * and delayed by [ActionExecutor.executeRespectingLock]; screen-independent
 * actions (flashlight, ringer, media, vibrate…) run immediately and leave the
 * display off.
 *
 * If the accessibility service is receiving POWER key events itself (devices
 * other than OriginOS), this receiver stands down and lets the matcher own
 * the gesture. Both paths claim through
 * [PowerButtonAccessibilityService.claimPowerChord] so one physical gesture
 * never runs twice.
 */
class PowerScreenReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "PowerScreenReceiver"
        private const val SCREEN_ON_UNLOCK_DELAY_MS = 80L
        private const val SCREEN_ON_SCREENSHOT_DELAY_MS = 450L
        private const val SCREEN_ON_OTHER_DELAY_MS = 40L
        private const val POWER_EVENT_WINDOW_MS = 700L
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_SCREEN_OFF && action != Intent.ACTION_SCREEN_ON) return
        if (ShortcutStore.isPaused(context) || isRecording(context)) return

        val now = SystemClock.uptimeMillis()
        if (KeyActivityTracker.powerHandledRecently(now, POWER_EVENT_WINDOW_MS)) {
            Log.i(TAG, "$action: POWER is delivered to accessibility; skipping inference")
            return
        }

        val screenWoke = action == Intent.ACTION_SCREEN_ON
        val gesture = PowerGestureClassifier.classify(
            shortcuts = ShortcutStore.getShortcuts(context),
            nowMs = now,
            heldVolumeDownMs = KeyActivityTracker.heldVolumeDownMs(),
            recentVolumeTaps = KeyActivityTracker.recentVolumeTaps(
                now,
                PowerGestureClassifier.SEQUENCE_GAP_MS,
            ),
        )
        if (gesture == null) {
            Log.i(TAG, "$action: no power gesture matched")
            return
        }

        val shortcut = gesture.shortcut
        val kind = if (gesture is InferredPowerGesture.Sequence) "sequence" else "chord"
        if (!PowerButtonAccessibilityService.claimPowerChord(now)) {
            Log.i(TAG, "$action: $kind already claimed, ignoring ${shortcut.name}")
            return
        }
        // The physical press belongs to this inferred POWER gesture: clear
        // any pending volume-only gesture in the accessibility matcher.
        PowerButtonAccessibilityService.suppressAfterInferredPower()

        Log.i(TAG, "Inferred POWER $kind from $action: ${shortcut.name}")
        saveDebugEvent(context, "android.intent", action, "Inferred $kind ${shortcut.name}")

        val appContext = context.applicationContext
        if (screenWoke) {
            val delayMs = when {
                ActionExecutor.needsUnlock(shortcut.action) -> SCREEN_ON_UNLOCK_DELAY_MS
                shortcut.action == ShortcutActions.SCREENSHOT -> SCREEN_ON_SCREENSHOT_DELAY_MS
                else -> SCREEN_ON_OTHER_DELAY_MS
            }
            Handler(Looper.getMainLooper()).postDelayed({
                runShortcut(appContext, shortcut, "Power $kind (screen woke)")
            }, delayMs)
        } else {
            // executeRespectingLock runs screen-independent actions right
            // away and wakes the display for actions that need it.
            runShortcut(appContext, shortcut, "Power $kind (screen off)")
        }
    }

    private fun isRecording(context: Context): Boolean =
        context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
            .getBoolean("hardware_recording", false)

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
}
