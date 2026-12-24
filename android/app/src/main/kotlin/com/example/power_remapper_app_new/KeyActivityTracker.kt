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
    private val downTimes = ConcurrentHashMap<String, Long>()
    private val lastUpTimes = ConcurrentHashMap<String, Long>()

    fun onDown(key: String, nowMs: Long = SystemClock.uptimeMillis()) {
        downTimes[key] = nowMs
    }

    fun onUp(key: String, nowMs: Long = SystemClock.uptimeMillis()) {
        downTimes.remove(key)
        lastUpTimes[key] = nowMs
    }

    fun keysHeld(): Set<String> = downTimes.keys.toSet()

    fun recentlyActiveKeys(windowMs: Long = 1200L): Set<String> {
        val now = SystemClock.uptimeMillis()
        val result = mutableSetOf<String>()
        for ((key, at) in downTimes) {
            if (now - at <= windowMs) result.add(key)
        }
        for ((key, at) in lastUpTimes) {
            if (now - at <= windowMs) result.add(key)
        }
        return result
    }

    fun recentVolumeKeys(windowMs: Long = 1200L): Set<String> =
        recentlyActiveKeys(windowMs).filter {
            it == TriggerKeys.VOLUME_UP || it == TriggerKeys.VOLUME_DOWN
        }.toSet()
}
