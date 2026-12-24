package com.example.power_remapper_app_new

import android.os.SystemClock

/** A POWER gesture inferred when POWER key events are hidden from us. */
sealed class InferredPowerGesture {
    abstract val shortcut: ShortcutConfig
    data class Chord(override val shortcut: ShortcutConfig) : InferredPowerGesture()
    data class Sequence(override val shortcut: ShortcutConfig) : InferredPowerGesture()
}

/**
 * Decides whether a screen change (or the Vivo power menu) came from
 * "Volume + Power" pressed together or from "Volume, then Power" pressed
 * one after another. Kept pure so it can be unit tested on the JVM.
 */
object PowerGestureClassifier {
    // A volume key released at most this long before the power press still
    // counts as "together" (sloppy chord), but only if no sequence mapping
    // matches the taps.
    const val TOGETHER_RELEASE_SLOP_MS = 120L
    const val SEQUENCE_GAP_MS = 2000L
    const val SEQUENCE_OVERLAP_MS = 150L
    const val LONG_PRESS_MS = 500L
    // Mirrors PowerButtonAccessibilityService.DISAMBIGUATION_MS: a competing
    // single/volume shortcut fires this long after the last volume tap.
    const val SINGLE_DISAMBIGUATION_MS = 500L
    private const val COMPETING_GRACE_MS = 60L

    fun classify(
        shortcuts: List<ShortcutConfig>,
        nowMs: Long = SystemClock.uptimeMillis(),
        heldVolumeDownMs: Map<String, Long> = emptyMap(),
        recentVolumeTaps: List<KeyActivityTracker.KeyTap> = emptyList(),
    ): InferredPowerGesture? {
        val enabled = shortcuts.filter { it.enabled }
        val powerShortcuts = enabled.filter {
            it.keys.contains(TriggerKeys.POWER) &&
                it.keys.size >= 2 &&
                (it.mode == ShortcutModes.SHORT_TOGETHER ||
                    it.mode == ShortcutModes.LONG_TOGETHER ||
                    it.mode == ShortcutModes.IN_SEQUENCE)
        }
        if (powerShortcuts.isEmpty()) return null

        // 1) Volume key(s) still held when the screen changed -> together.
        val held = heldVolumeDownMs.keys.filter { isVolume(it) }.toSet()
        if (held.isNotEmpty()) {
            val earliestDown = held.minOf { heldVolumeDownMs.getValue(it) }
            val holdMs = (nowMs - earliestDown).coerceAtLeast(0L)
            val chord = matchChord(powerShortcuts, held, holdMs) ?: return null
            return InferredPowerGesture.Chord(chord)
        }

        // 2) Volume key was released before the power press.
        val taps = recentVolumeTaps
            .filter { isVolume(it.key) && it.upMs <= nowMs }
            .sortedBy { it.upMs }
        val last = taps.lastOrNull() ?: return null
        val sinceUp = nowMs - last.upMs
        if (sinceUp < 0 || sinceUp > SEQUENCE_GAP_MS) return null

        // Keys tapped one after another: a matching sequence mapping wins
        // over the together mapping.
        val sequence = matchSequence(powerShortcuts, enabled, taps, nowMs)
        if (sequence != null) return InferredPowerGesture.Sequence(sequence)

        // Sloppy chord fallback: volume was released a hair before power.
        if (sinceUp <= TOGETHER_RELEASE_SLOP_MS) {
            val slopKeys = taps
                .filter { it.upMs >= nowMs - TOGETHER_RELEASE_SLOP_MS }
                .map { it.key }
                .toSet()
            if (slopKeys.isNotEmpty()) {
                val holdMs = (last.upMs - last.downMs).coerceAtLeast(0L)
                val chord = matchChord(powerShortcuts, slopKeys, holdMs)
                if (chord != null) return InferredPowerGesture.Chord(chord)
            }
        }
        return null
    }

    private fun matchChord(
        powerShortcuts: List<ShortcutConfig>,
        volumeKeys: Set<String>,
        holdMs: Long,
    ): ShortcutConfig? {
        val candidates = powerShortcuts.filter { s ->
            (s.mode == ShortcutModes.SHORT_TOGETHER ||
                s.mode == ShortcutModes.LONG_TOGETHER) &&
                s.keys.size == volumeKeys.size + 1 &&
                s.keys.toSet() == volumeKeys + TriggerKeys.POWER
        }
        if (candidates.isEmpty()) return null
        val shortCut = candidates.firstOrNull { it.mode == ShortcutModes.SHORT_TOGETHER }
        val longCut = candidates.firstOrNull { it.mode == ShortcutModes.LONG_TOGETHER }
        return when {
            shortCut != null && longCut != null ->
                if (holdMs >= LONG_PRESS_MS) longCut else shortCut
            shortCut != null -> shortCut
            else -> longCut
        }
    }

    private fun matchSequence(
        powerShortcuts: List<ShortcutConfig>,
        allShortcuts: List<ShortcutConfig>,
        taps: List<KeyActivityTracker.KeyTap>,
        nowMs: Long,
    ): ShortcutConfig? {
        val candidates = powerShortcuts
            .filter {
                it.mode == ShortcutModes.IN_SEQUENCE &&
                    it.keys.size >= 2 &&
                    it.keys.last() == TriggerKeys.POWER
            }
            // Only volume keys before POWER can be observed while POWER is
            // hidden, so longer sequences ending in POWER are matchable too.
            .filter { it.keys.dropLast(1).all { k -> isVolume(k) } }
            .sortedByDescending { it.keys.size }

        for (shortcut in candidates) {
            val prefix = shortcut.keys.dropLast(1)
            if (taps.size < prefix.size) continue
            val chosen = taps.takeLast(prefix.size)
            if (chosen.map { it.key } != prefix) continue
            val gapsOk = chosen.zipWithNext().all { (a, b) ->
                val gap = b.downMs - a.upMs
                gap >= -SEQUENCE_OVERLAP_MS && gap <= SEQUENCE_GAP_MS
            }
            if (!gapsOk) continue
            // A competing single/volume shortcut on the prefix would have
            // fired after the 500 ms disambiguation window and cleared taps.
            val maxWait = if (hasCompetingPrefixShortcut(allShortcuts, prefix)) {
                SINGLE_DISAMBIGUATION_MS + COMPETING_GRACE_MS
            } else {
                SEQUENCE_GAP_MS
            }
            val sinceUp = nowMs - chosen.last().upMs
            if (sinceUp in 0..maxWait) return shortcut
        }
        return null
    }

    private fun hasCompetingPrefixShortcut(
        allShortcuts: List<ShortcutConfig>,
        prefix: List<String>,
    ): Boolean {
        val prefixSet = prefix.toSet()
        return allShortcuts.any { s ->
            if (!s.enabled) return@any false
            when (s.mode) {
                ShortcutModes.SINGLE_PRESS ->
                    prefix.size == 1 && s.keys.size == 1 && s.keys.first() == prefix.first()
                ShortcutModes.SHORT_TOGETHER, ShortcutModes.LONG_TOGETHER ->
                    prefix.size >= 2 &&
                        s.keys.size == prefix.size &&
                        s.keys.toSet() == prefixSet
                else -> false
            }
        }
    }

    private fun isVolume(key: String): Boolean =
        key == TriggerKeys.VOLUME_UP || key == TriggerKeys.VOLUME_DOWN
}
