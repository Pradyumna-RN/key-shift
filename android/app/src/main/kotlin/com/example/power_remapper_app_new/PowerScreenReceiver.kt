package com.example.power_remapper_app_new

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log

/**
 * Manifest-registered receiver for ACTION_SCREEN_OFF.
 *
 * OriginOS never delivers KEYCODE_POWER to accessibility services, but a
 * short power press reliably turns the screen off. If the user was pressing
 * a volume key at that moment, treat it as "Volume + Power" and run the
 * matching together shortcut after waking the screen.
 */
class PowerScreenReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "PowerScreenReceiver"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_SCREEN_OFF) return
        if (ShortcutStore.isPaused(context)) return

        val volKeys = KeyActivityTracker.recentVolumeKeys(900L)
        if (volKeys.isEmpty()) return

        val shortcut = ShortcutStore.getShortcuts(context)
            .filter { it.enabled && it.keys.contains(TriggerKeys.POWER) }
            .filter {
                it.mode == ShortcutModes.SHORT_TOGETHER ||
                    it.mode == ShortcutModes.LONG_TOGETHER
            }
            .filter { (it.keys.toSet() - TriggerKeys.POWER) == volKeys }
            .maxByOrNull { it.keys.size }
            ?: return

        Log.i(TAG, "Inferred POWER chord from screen-off: ${shortcut.name} ($volKeys)")
        val prefs = context.getSharedPreferences(
            PowerButtonAccessibilityService.DEBUG_PREFS, Context.MODE_PRIVATE
        )
        prefs.edit()
            .putString("last_event_pkg", "android.intent")
            .putString("last_event_class", "ACTION_SCREEN_OFF")
            .putString("last_event_text", "Inferred ${shortcut.name}")
            .apply()

        wakeScreen(context)
        Handler(Looper.getMainLooper()).postDelayed({
            ActionExecutor.execute(context, shortcut, "Power chord")
        }, 450)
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
