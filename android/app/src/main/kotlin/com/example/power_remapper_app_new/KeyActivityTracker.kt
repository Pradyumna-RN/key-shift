package com.example.power_remapper_app_new

import android.os.SystemClock
import java.util.concurrent.ConcurrentHashMap

/**
 * In-process record of recent hardware key activity, shared by the
 * accessibility service, the screen-off receiver and the Assistant session.
 *
 * Needed because OriginOS intercepts POWER before accessibility services
 * see it: key combinations involving POWER must be inferred from nearby
 * volume key activity + screen-off / Assistant launch.
 */
object KeyActivityTracker {
    /** One completed press: key down -> key up. */
    data class KeyTap(val key: String, val downMs: Long, val upMs: Long)

    private const val MAX_TAP_HISTORY = 8

    private val downTimes = ConcurrentHashMap<String, Long>()
    private val lastUpTimes = ConcurrentHashMap<String, Long>()
    private val tapHistory = ArrayDeque<KeyTap>()

    @Volatile
    private var lastPowerHandledMs = 0L

    fun onDown(key: String, nowMs: Long = SystemClock.uptimeMillis()) {
        downTimes[key] = nowMs
    }

    fun onUp(key: String, nowMs: Long = SystemClock.uptimeMillis()) {
        val downAt = downTimes.remove(key)
        lastUpTimes[key] = nowMs
        if (downAt != null) {
            synchronized(tapHistory) {
                tapHistory.addLast(KeyTap(key, downAt, nowMs))
                while (tapHistory.size > MAX_TAP_HISTORY) tapHistory.removeFirst()
            }
        }
    }

    /**
     * Called when the accessibility service itself handles a POWER event
     * (i.e. POWER is delivered to key filtering on this device). The screen
     * receiver uses this to stand down so it doesn't infer a second gesture.
     */
    fun markPowerHandledByService(nowMs: Long = SystemClock.uptimeMillis()) {
        lastPowerHandledMs = nowMs
    }

    fun powerHandledRecently(
        nowMs: Long = SystemClock.uptimeMillis(),
        windowMs: Long = 700L,
    ): Boolean {
        val at = lastPowerHandledMs
        return at != 0L && nowMs >= at && nowMs - at <= windowMs
    }

    fun keysHeld(): Set<String> = downTimes.keys.toSet()

    fun heldVolumeDownMs(): Map<String, Long> =
        downTimes.filterKeys { isVolumeKey(it) }

    /** Volume taps that finished within [windowMs] before [nowMs], oldest first. */
    fun recentVolumeTaps(
        nowMs: Long = SystemClock.uptimeMillis(),
        windowMs: Long = PowerGestureClassifier.SEQUENCE_GAP_MS,
    ): List<KeyTap> = synchronized(tapHistory) {
        tapHistory.filter {
            isVolumeKey(it.key) && nowMs - it.upMs in 0..windowMs
        }
    }

    fun recentlyActiveKeys(windowMs: Long = 1200L): Set<String> {
        val now = SystemClock.uptimeMillis()
        val result = mutableSetOf<String>()
        // Keys still held count as active no matter how long they were held.
        result.addAll(downTimes.keys)
        for ((key, at) in lastUpTimes) {
            if (now - at <= windowMs) result.add(key)
        }
        return result
    }

    fun recentVolumeKeys(windowMs: Long = 1200L): Set<String> =
        recentlyActiveKeys(windowMs).filter { isVolumeKey(it) }.toSet()

    private fun isVolumeKey(key: String): Boolean =
        key == TriggerKeys.VOLUME_UP || key == TriggerKeys.VOLUME_DOWN
}
