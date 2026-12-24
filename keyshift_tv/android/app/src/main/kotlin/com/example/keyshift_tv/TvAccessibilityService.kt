package com.example.keyshift_tv

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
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
 *  - A Press mapping fires on the button down (lowest latency) unless a
 *    Long-press mapping exists for the same button, in which case Press fires
 *    on release if the key was not held long enough.
 */
class TvAccessibilityService : AccessibilityService() {
    companion object {
        const val TAG = "TvAccessibilityService"
        private const val LONG_PRESS_MS = 500L
    }

    private data class KeyState(
        val single: TvMapping?,
        val long: TvMapping?,
        var longFired: Boolean = false,
        var firedOnDown: Boolean = false,
        var longRunnable: Runnable? = null,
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
            val long = active.firstOrNull { it.trigger == TvTriggers.LONG_PRESS }
            if (single == null && long == null) return false

            // Drop any stale state for this key from an earlier gesture.
            keyStates.remove(keyCode)?.let { stale ->
                stale.longRunnable?.let { handler.removeCallbacks(it) }
            }
            val state = KeyState(single = single, long = long)
            keyStates[keyCode] = state

            if (long != null) {
                val runnable = Runnable {
                    val current = keyStates[keyCode] ?: return@Runnable
                    if (current.longFired) return@Runnable
                    current.longFired = true
                    current.longRunnable = null
                    Log.i(TAG, "Long press $keyCode -> ${long.action}")
                    fire(long)
                }
                state.longRunnable = runnable
                handler.postDelayed(runnable, LONG_PRESS_MS)
            } else if (single != null) {
                // No long-press mapping competes: act immediately on key down.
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
        val state = keyStates.remove(keyCode) ?: return false
        state.longRunnable?.let { handler.removeCallbacks(it) }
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
}
