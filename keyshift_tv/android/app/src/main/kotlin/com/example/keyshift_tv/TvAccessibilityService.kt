package com.example.keyshift_tv

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.accessibilityservice.GestureDescription
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Path
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

/**
 * Intercepts hardware key events from the TV remote and runs mapped actions.
 *
 * Timing / matching strategy ported from the phone app's proven
 * PowerButtonAccessibilityService:
 *  - Monotonic [SystemClock.uptimeMillis] for all gesture timing.
 *  - Long-press timer at [LONG_PRESS_MS] with a release-time fallback at
 *    [LONG_RELEASE_MIN_MS] (or [LONG_ONLY_RELEASE_MIN_MS] when no short/double
 *    action competes for the same button), so a delayed handler never causes a
 *    missed long press.
 *  - Double-press disambiguation on release with a [DOUBLE_PRESS_GAP_MS] window
 *    and a single-press fallback timer when no second press arrives.
 *  - Post-fire suppression of trailing auto-repeat / UP events and a short
 *    cooldown, plus a partial WakeLock while an action executes.
 *  - Unmapped buttons always pass through untouched.
 */
class TvAccessibilityService : AccessibilityService() {
    companion object {
        const val TAG = "TvAccessibilityService"
        private const val LONG_PRESS_MS = 500L
        private const val LONG_RELEASE_MIN_MS = 400L
        private const val LONG_ONLY_RELEASE_MIN_MS = 250L
        private const val SHORT_MAX_MS = 480L
        private const val DOUBLE_PRESS_GAP_MS = 350L
        private const val POST_FIRE_SUPPRESS_MS = 550L
        private const val COOLDOWN_MS = 200L
        private const val WAKELOCK_MS = 2000L
    }

    private data class KeyGesture(
        val keyCode: Int,
        val single: TvMapping?,
        val double: TvMapping?,
        val long: TvMapping?,
        val downAt: Long,
        var longFired: Boolean = false,
        var doubleFired: Boolean = false,
        var firedOnDown: Boolean = false,
        var longRunnable: Runnable? = null,
    )

    private class FirstTap(
        val upAt: Long,
        val single: TvMapping?,
    ) {
        var runnable: Runnable? = null
    }

    private val handler = Handler(Looper.getMainLooper())
    private val gestures = mutableMapOf<Int, KeyGesture>()
    private val pendingFirstTap = mutableMapOf<Int, FirstTap>()
    private val suppressedKeys = mutableSetOf<Int>()
    private var suppressUntilMs = 0L
    private var cooldownUntilMs = 0L
    private var wakeLock: PowerManager.WakeLock? = null
    private var mappings: List<TvMapping> = emptyList()
    private var captureSuppressKeyCode = -1
    private var screenReceiverRegistered = false
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            // Mirrors the phone app's PowerScreenReceiver: clear any pending
            // gesture and black overlay whenever the screen state changes,
            // including POWER presses the OEM never delivers to accessibility.
            BlackScreenOverlay.dismiss()
            clearAllState()
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        val info = serviceInfo ?: AccessibilityServiceInfo()
        info.flags = info.flags or AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS
        info.eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        info.feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
        info.notificationTimeout = 10
        serviceInfo = info

        TvActionExecutor.accessibilityService = this
        TvRuntimeState.serviceConnected = true
        registerScreenReceiver()
        reloadMappings()
        Log.i(TAG, "Service connected; ${mappings.size} mappings loaded")
    }

    private fun registerScreenReceiver() {
        if (screenReceiverRegistered) return
        try {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(screenReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(screenReceiver, filter)
            }
            screenReceiverRegistered = true
        } catch (e: Exception) {
            Log.w(TAG, "Failed to register screen-state receiver", e)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Only hardware key filtering is used; window events are not inspected.
    }

    override fun onInterrupt() {
        teardown()
        Log.i(TAG, "Service interrupted")
    }

    override fun onUnbind(intent: Intent?): Boolean {
        teardown()
        TvRuntimeState.serviceConnected = false
        if (TvActionExecutor.accessibilityService === this) {
            TvActionExecutor.accessibilityService = null
        }
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        teardown()
        TvRuntimeState.serviceConnected = false
        if (TvActionExecutor.accessibilityService === this) {
            TvActionExecutor.accessibilityService = null
        }
        super.onDestroy()
    }

    private fun reloadMappings() {
        mappings = TvMappingStore.getMappings(this)
    }

    private fun teardown() {
        if (screenReceiverRegistered) {
            runCatching { unregisterReceiver(screenReceiver) }
            screenReceiverRegistered = false
        }
        clearAllState()
    }

    private fun clearAllState() {
        BlackScreenOverlay.dismiss()
        gestures.values.forEach { g -> g.longRunnable?.let { handler.removeCallbacks(it) } }
        gestures.clear()
        pendingFirstTap.values.forEach { t -> t.runnable?.let { handler.removeCallbacks(it) } }
        pendingFirstTap.clear()
        suppressedKeys.clear()
        suppressUntilMs = 0L
        cooldownUntilMs = 0L
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun cancelGesture(keyCode: Int) {
        gestures.remove(keyCode)?.longRunnable?.let { handler.removeCallbacks(it) }
    }

    private fun cancelPendingFirstTap(keyCode: Int) {
        pendingFirstTap.remove(keyCode)?.runnable?.let { handler.removeCallbacks(it) }
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        val keyCode = event.keyCode
        val action = event.action
        if (action != KeyEvent.ACTION_DOWN && action != KeyEvent.ACTION_UP) {
            return super.onKeyEvent(event)
        }

        // Any remote button restores the normal screen and passes through
        // untouched to the app that was visible before the black overlay.
        if (BlackScreenOverlay.isShown && action == KeyEvent.ACTION_DOWN) {
            BlackScreenOverlay.dismiss()
            return false
        }

        // Capture mode: consume the first press and report it to the UI.
        if (TvKeyCaptureState.active && action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
            TvKeyCaptureState.active = false
            captureSuppressKeyCode = keyCode
            val label = TvRemoteKeyLabels.friendly(keyCode)
            TvRuntimeState.recordKey(keyCode, label)
            TvKeyEvents.listener?.invoke(
                mapOf("keyCode" to keyCode, "keyLabel" to label)
            )
            Log.i(TAG, "Captured remote key $keyCode ($label)")
            return true
        }
        if (keyCode == captureSuppressKeyCode) {
            if (action == KeyEvent.ACTION_UP) captureSuppressKeyCode = -1
            return true
        }

        if (action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
            TvRuntimeState.recordKey(keyCode, TvRemoteKeyLabels.friendly(keyCode))
        }

        // Our own UI (or paused listening) always gets raw remote keys.
        if (KeyShiftTvAppState.uiVisible || TvMappingStore.isPaused(this)) {
            return false
        }

        val now = SystemClock.uptimeMillis()

        // Post-fire suppression swallows trailing auto-repeat and UP events
        // from the press that just fired, but a brand-new press breaks out.
        if (now < suppressUntilMs && keyCode in suppressedKeys) {
            if (action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                suppressedKeys.remove(keyCode)
                if (suppressedKeys.isEmpty()) suppressUntilMs = 0L
                if (cooldownUntilMs > now) return true
            } else {
                return true
            }
        }

        if (action == KeyEvent.ACTION_DOWN && event.repeatCount > 0) {
            // Consume auto-repeat while a gesture or double-press wait is active.
            return gestures.containsKey(keyCode) || pendingFirstTap.containsKey(keyCode)
        }

        return if (action == KeyEvent.ACTION_DOWN) {
            onKeyDown(keyCode, now)
        } else {
            onKeyUp(keyCode, now)
        }
    }

    private fun onKeyDown(keyCode: Int, now: Long): Boolean {
        reloadMappings()
        val active = mappings.filter { it.enabled && it.keyCode == keyCode }
        val single = active.firstOrNull { it.trigger == TvTriggers.PRESS }
        val double = active.firstOrNull { it.trigger == TvTriggers.DOUBLE_PRESS }
        val long = active.firstOrNull { it.trigger == TvTriggers.LONG_PRESS }
        if (single == null && double == null && long == null) return false

        if (now < cooldownUntilMs) return true

        // Second press within the double-press window?
        val pending = pendingFirstTap[keyCode]
        if (pending != null) {
            cancelPendingFirstTap(keyCode)
            if (now - pending.upAt <= DOUBLE_PRESS_GAP_MS && double != null) {
                val g = KeyGesture(
                    keyCode = keyCode,
                    single = single,
                    double = double,
                    long = long,
                    downAt = now,
                    doubleFired = true,
                )
                gestures[keyCode] = g
                Log.i(TAG, "Double press started for $keyCode")
                return true
            }
        }

        cancelGesture(keyCode)
        val g = KeyGesture(
            keyCode = keyCode,
            single = single,
            double = double,
            long = long,
            downAt = now,
        )
        gestures[keyCode] = g

        if (long != null) {
            val delay = (g.downAt + LONG_PRESS_MS - now).coerceAtLeast(40L)
            val runnable = Runnable {
                val current = gestures[keyCode]
                if (current !== g || current.longFired || current.doubleFired) return@Runnable
                current.longFired = true
                current.longRunnable = null
                Log.i(TAG, "Long press (timer) $keyCode -> ${long.action}")
                fire(long)
            }
            g.longRunnable = runnable
            handler.postDelayed(runnable, delay)
        }

        // Fast path: only a single-press action exists, so fire immediately
        // on key down with zero added latency.
        if (single != null && double == null && long == null) {
            g.firedOnDown = true
            Log.i(TAG, "Press $keyCode -> ${single.action}")
            fire(single)
        }
        return true
    }

    private fun onKeyUp(keyCode: Int, now: Long): Boolean {
        val g = gestures[keyCode] ?: return false
        g.longRunnable?.let { handler.removeCallbacks(it) }
        g.longRunnable = null

        if (g.doubleFired) {
            cancelGesture(keyCode)
            g.double?.let {
                Log.i(TAG, "Double press $keyCode -> ${it.action}")
                fire(it)
            }
            return true
        }
        if (g.longFired) {
            cancelGesture(keyCode)
            return true
        }

        val heldMs = now - g.downAt
        val longReleaseMin =
            if (g.single == null && g.double == null) LONG_ONLY_RELEASE_MIN_MS
            else LONG_RELEASE_MIN_MS

        // Release-time fallback: catches holds that ended just before the
        // 500ms timer fired, or when the main thread was busy.
        if (g.long != null && heldMs >= longReleaseMin) {
            cancelGesture(keyCode)
            Log.i(TAG, "Long press (release ${heldMs}ms) $keyCode -> ${g.long.action}")
            fire(g.long)
            return true
        }

        if (g.double != null) {
            cancelGesture(keyCode)
            val firstTap = FirstTap(upAt = now, single = g.single)
            val runnable = Runnable {
                if (pendingFirstTap[keyCode] !== firstTap) return@Runnable
                pendingFirstTap.remove(keyCode)
                firstTap.single?.let {
                    Log.i(TAG, "Single press (double window expired) $keyCode -> ${it.action}")
                    fire(it)
                }
            }
            firstTap.runnable = runnable
            pendingFirstTap[keyCode] = firstTap
            handler.postDelayed(runnable, DOUBLE_PRESS_GAP_MS)
            return true
        }

        cancelGesture(keyCode)
        if (!g.firedOnDown && g.single != null && heldMs <= SHORT_MAX_MS) {
            Log.i(TAG, "Short release ${heldMs}ms $keyCode -> ${g.single.action}")
            fire(g.single)
        }
        return true
    }

    private fun acquireWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            if (wakeLock == null) {
                wakeLock = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK, "KeyShiftTV:Trigger"
                ).apply { setReferenceCounted(false) }
            }
            wakeLock?.acquire(WAKELOCK_MS)
        } catch (e: Exception) {
            Log.w(TAG, "Failed to acquire wake lock", e)
        }
    }

    private fun fire(mapping: TvMapping) {
        if (TvMappingStore.isPaused(this)) return
        acquireWakeLock()
        val now = SystemClock.uptimeMillis()
        suppressUntilMs = now + POST_FIRE_SUPPRESS_MS
        suppressedKeys.add(mapping.keyCode)
        cooldownUntilMs = now + COOLDOWN_MS
        cancelGesture(mapping.keyCode)
        cancelPendingFirstTap(mapping.keyCode)
        TvActionExecutor.execute(this, mapping, "remote ${mapping.keyLabel}")
    }

    fun performSwipe(direction: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
        val dm = resources.displayMetrics
        val w = dm.widthPixels.toFloat()
        val h = dm.heightPixels.toFloat()
        val cx = w / 2f
        val cy = h / 2f
        val dx = w * 0.25f
        val dy = h * 0.25f
        val path = Path()
        when (direction) {
            "up" -> { path.moveTo(cx, cy + dy); path.lineTo(cx, cy - dy) }
            "down" -> { path.moveTo(cx, cy - dy); path.lineTo(cx, cy + dy) }
            "left" -> { path.moveTo(cx + dx, cy); path.lineTo(cx - dx, cy) }
            "right" -> { path.moveTo(cx - dx, cy); path.lineTo(cx + dx, cy) }
            else -> return false
        }
        val stroke = GestureDescription.StrokeDescription(path, 0, 250)
        val gesture = GestureDescription.Builder().addStroke(stroke).build()
        return dispatchGesture(gesture, null, null)
    }
}
