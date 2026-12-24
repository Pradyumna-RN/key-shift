package com.example.power_remapper_app_new

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PowerGestureClassifierTest {
    private val now = 10_000L

    private fun shortcut(
        id: String,
        mode: String,
        keys: List<String>,
        action: String = "flashlight_toggle",
        enabled: Boolean = true,
    ) = ShortcutConfig(
        id = id,
        name = id,
        mode = mode,
        keys = keys,
        action = action,
        enabled = enabled,
    )

    private fun togetherUpPower() = shortcut(
        "together",
        ShortcutModes.SHORT_TOGETHER,
        listOf(TriggerKeys.VOLUME_UP, TriggerKeys.POWER),
        "flashlight_toggle",
    )

    private fun sequenceUpPower() = shortcut(
        "sequence",
        ShortcutModes.IN_SEQUENCE,
        listOf(TriggerKeys.VOLUME_UP, TriggerKeys.POWER),
        "screenshot",
    )

    private fun tap(key: String, down: Long, up: Long) =
        KeyActivityTracker.KeyTap(key, down, up)

    @Test
    fun heldVolumeKeyAtScreenChangeIsTogether() {
        val shortcuts = listOf(togetherUpPower())
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = mapOf(TriggerKeys.VOLUME_UP to now - 120L),
            recentVolumeTaps = emptyList(),
        )
        assertTrue(gesture is InferredPowerGesture.Chord)
        assertEquals("together", gesture?.shortcut?.id)
    }

    @Test
    fun sequenceWinsOverTogetherWhenVolumeTappedThenPower() {
        val shortcuts = listOf(togetherUpPower(), sequenceUpPower())
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = emptyMap(),
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 400L, now - 320L)),
        )
        assertTrue(gesture is InferredPowerGesture.Sequence)
        assertEquals("sequence", gesture?.shortcut?.id)
    }

    @Test
    fun releasedVolumeWithNoSequenceDoesNotFireTogetherAfterSlop() {
        val shortcuts = listOf(togetherUpPower())
        // 300 ms after release: clearly tapped in sequence, not a chord.
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = emptyMap(),
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 380L, now - 300L)),
        )
        assertNull(gesture)
    }

    @Test
    fun sloppyChordFallbackWhenNoSequenceMappingExists() {
        val shortcuts = listOf(togetherUpPower())
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = emptyMap(),
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 150L, now - 80L)),
        )
        assertTrue(gesture is InferredPowerGesture.Chord)
        assertEquals("together", gesture?.shortcut?.id)
    }

    @Test
    fun oldVolumeTapDoesNotTriggerTogether() {
        val shortcuts = listOf(togetherUpPower())
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = emptyMap(),
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 1000L, now - 900L)),
        )
        assertNull(gesture)
    }

    @Test
    fun shortAndLongTogetherChooseByHoldDuration() {
        val short = togetherUpPower()
        val long = shortcut(
            "long_together",
            ShortcutModes.LONG_TOGETHER,
            listOf(TriggerKeys.VOLUME_UP, TriggerKeys.POWER),
        )
        val shortcuts = listOf(short, long)
        val quick = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = mapOf(TriggerKeys.VOLUME_UP to now - 100L),
        )
        val held = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = mapOf(TriggerKeys.VOLUME_UP to now - 700L),
        )
        assertEquals("together", quick?.shortcut?.id)
        assertEquals("long_together", held?.shortcut?.id)
    }

    @Test
    fun competingSinglePressLimitsSequenceWindow() {
        val single = shortcut(
            "single_up",
            ShortcutModes.SINGLE_PRESS,
            listOf(TriggerKeys.VOLUME_UP),
            "volume_up",
        )
        val shortcuts = listOf(togetherUpPower(), sequenceUpPower(), single)
        // Within the 500 ms disambiguation window: sequence still matches.
        val quick = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 500L, now - 450L)),
        )
        // After 500 ms the single press already fired and cleared taps;
        // the receiver must not run the sequence a second time.
        val late = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 900L, now - 800L)),
        )
        assertTrue(quick is InferredPowerGesture.Sequence)
        assertNull(late)
    }

    @Test
    fun sequenceWithoutCompetingSinglePressAllowsLongerGap() {
        val shortcuts = listOf(sequenceUpPower())
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            recentVolumeTaps = listOf(tap(TriggerKeys.VOLUME_UP, now - 1000L, now - 850L)),
        )
        assertTrue(gesture is InferredPowerGesture.Sequence)
        assertEquals("sequence", gesture?.shortcut?.id)
    }

    @Test
    fun multiStepVolumeSequenceEndingInPowerMatches() {
        val sequence = shortcut(
            "up_down_power",
            ShortcutModes.IN_SEQUENCE,
            listOf(TriggerKeys.VOLUME_UP, TriggerKeys.VOLUME_DOWN, TriggerKeys.POWER),
        )
        val gesture = PowerGestureClassifier.classify(
            shortcuts = listOf(togetherUpPower(), sequence),
            nowMs = now,
            recentVolumeTaps = listOf(
                tap(TriggerKeys.VOLUME_UP, now - 900L, now - 850L),
                tap(TriggerKeys.VOLUME_DOWN, now - 800L, now - 750L),
            ),
        )
        assertTrue(gesture is InferredPowerGesture.Sequence)
        assertEquals("up_down_power", gesture?.shortcut?.id)
    }

    @Test
    fun disabledShortcutsAreIgnored() {
        val shortcuts = listOf(
            togetherUpPower().copy(enabled = false),
            sequenceUpPower().copy(enabled = false),
        )
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = mapOf(TriggerKeys.VOLUME_UP to now - 100L),
        )
        assertNull(gesture)
    }
}
