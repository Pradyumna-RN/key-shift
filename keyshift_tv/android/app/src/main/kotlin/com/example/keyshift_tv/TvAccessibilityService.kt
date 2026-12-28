package com.example.keyshift_tv

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.graphics.Path
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

/**
 * Intercepts hardware key events from the TV remote and runs mapped actions.
 *
 * Rules:
 *  - Unmapped buttons always pass through untouched.
 *  - While KeyShift TV is on screen, or when listening is paused, every key
 *    passes through so normal navigation works.
 *  - While "Capture remote button" is active, the next key press is consumed
 *    and reported to the app UI instead of running an action.
 *  - One button can have up to three independent actions: single press,
 *    double press and long press. Unassigned triggers keep the normal
 *    behaviour of the remote button.
 */
class TvAccessibilityService : AccessibilityService() {
    companion object {
        const val TAG = "TvAccessibilityService"
        private const val LONG_PRESS_MS = 500L
        private const val DOUBLE_PRESS_WINDOW_MS = 350L
    }

    private data class KeyState(
        val single: TvMapping?,
        val double: TvMapping?,
        val long: TvMapping?,
        var longFired: Boolean = false,
        var doubleFired: Boolean = false,
        var firedOnDown: Boolean = false,
        var awaitingSecondPress: Boolean = false,
        var firstUpTime: Long = 0L,
        var longRunnable: Runnable? = null,
        var doubleRunnable: Runnable? = null,
    )

    private val handler = Handler(Looper.getMainLooper())
    private val keyStates = mutableMapOf<Int, KeyState>()
    private var mappings: List<TvMapping> = emptyList()
    private var captureSuppressKeyCode = -1

    override fun onServiceConnected() {
        super.onServiceConnected()
        val info = serviceInfo ?: AccessibilityServiceInfo()
        info.flags = info.flags or AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS
        info.eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        info.feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
        info.notificationTimeout = 0
        serviceInfo = info

        TvActionExecutor.accessibilityService = this
        TvRuntimeState.serviceConnected = true
        reloadMappings()
        Log.i(TAG, "Service connected; ${mappings.size} mappings loaded")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Only hardware key filtering is used; window events are not inspected.
    }

    override fun onInterrupt() {
        clearKeyStates()
        Log.i(TAG, "Service interrupted")
    }

    override fun onUnbind(intent: Intent?): Boolean {
        clearKeyStates()
        TvRuntimeState.serviceConnected = false
        if (TvActionExecutor.accessibilityService === this) {
            TvActionExecutor.accessibilityService = null
        }
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        clearKeyStates()
        TvRuntimeState.serviceConnected = false
        if (TvActionExecutor.accessibilityService === this) {
            TvActionExecutor.accessibilityService = null
        }
        super.onDestroy()
    }

    private fun reloadMappings() {
        mappings = TvMappingStore.getMappings(this)
    }

    private fun clearKeyStates() {
        keyStates.values.forEach { state ->
            state.longRunnable?.let { handler.removeCallbacks(it) }
            state.doubleRunnable?.let { handler.removeCallbacks(it) }
        }
        keyStates.clear()
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        val keyCode = event.keyCode
        val action = event.action
        if (action != KeyEvent.ACTION_DOWN && action != KeyEvent.ACTION_UP) {
            return super.onKeyEvent(event)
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

        if (action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
            reloadMappings()
            val active = mappings.filter { it.enabled && it.keyCode == keyCode }
            val single = active.firstOrNull { it.trigger == TvTriggers.PRESS }
            val double = active.firstOrNull { it.trigger == TvTriggers.DOUBLE_PRESS }
            val long = active.firstOrNull { it.trigger == TvTriggers.LONG_PRESS }
            if (single == null && double == null && long == null) return false

            // Second press within the double-press window after a short first release.
            val pending = keyStates[keyCode]
            if (pending != null && pending.awaitingSecondPress &&
                System.currentTimeMillis() - pending.firstUpTime <= DOUBLE_PRESS_WINDOW_MS
            ) {
                pending.doubleRunnable?.let { handler.removeCallbacks(it) }
                pending.doubleRunnable = null
                pending.awaitingSecondPress = false
                pending.doubleFired = true
                Log.i(TAG, "Double press $keyCode -> ${double?.action}")
                double?.let { fire(it) }
                return true
            }

            // Drop any stale state for this key from an earlier gesture.
            keyStates.remove(keyCode)?.let { stale ->
                stale.longRunnable?.let { handler.removeCallbacks(it) }
                stale.doubleRunnable?.let { handler.removeCallbacks(it) }
            }
            val state = KeyState(single = single, double = double, long = long)
            keyStates[keyCode] = state

            if (long != null) {
                // Long press fires after holding the button for 0.5s.
                val runnable = Runnable {
                    val current = keyStates[keyCode] ?: return@Runnable
                    if (current.longFired || current.doubleFired) return@Runnable
                    current.longFired = true
                    current.longRunnable = null
                    Log.i(TAG, "Long press $keyCode -> ${long.action}")
                    fire(long)
                }
                state.longRunnable = runnable
                handler.postDelayed(runnable, LONG_PRESS_MS)
            }

            // Fire single press immediately only when no ambiguity exists
            // (no double or long mapping on this button).
            if (long == null && double == null && single != null) {
                state.firedOnDown = true
                Log.i(TAG, "Press $keyCode -> ${single.action}")
                fire(single)
            }
            return true
        }

        if (action == KeyEvent.ACTION_DOWN) {
            // Auto-repeat of a mapped key: consume while held.
            return keyStates.containsKey(keyCode)
        }

        // ACTION_UP
        val state = keyStates[keyCode] ?: return false
        state.longRunnable?.let { handler.removeCallbacks(it) }
        state.longRunnable = null

        if (state.doubleFired || state.longFired) {
            keyStates.remove(keyCode)
            return true
        }

        if (state.double != null) {
            // Wait briefly for a possible second press before deciding
            // between single press and double press.
            state.awaitingSecondPress = true
            state.firstUpTime = System.currentTimeMillis()
            val runnable = Runnable {
                val current = keyStates[keyCode] ?: return@Runnable
                if (!current.awaitingSecondPress) return@Runnable
                keyStates.remove(keyCode)
                if (!current.longFired && !current.firedOnDown) {
                    current.single?.let {
                        Log.i(TAG, "Short release $keyCode -> ${it.action}")
                        fire(it)
                    }
                }
            }
            state.doubleRunnable = runnable
            handler.postDelayed(runnable, DOUBLE_PRESS_WINDOW_MS)
            return true
        }

        keyStates.remove(keyCode)
        if (!state.longFired && !state.firedOnDown && state.single != null) {
            Log.i(TAG, "Short release $keyCode -> ${state.single.action}")
            fire(state.single)
        }
        return true
    }

    private fun fire(mapping: TvMapping) {
        if (TvMappingStore.isPaused(this)) return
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
