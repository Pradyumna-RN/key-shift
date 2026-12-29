package com.example.power_remapper_app_new

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TriggerSequenceTest {
    @Test
    fun dynamicDeviceButtonsAreSupported() {
        assertTrue(TriggerKeys.isSupported(TriggerKeys.POWER))
        assertTrue(TriggerKeys.isSupported(TriggerKeys.BUTTON_A))
        assertTrue(TriggerKeys.isSupported("KEY_BUTTON_1"))
        assertTrue(TriggerKeys.isSupported("KEY_A"))
        assertFalse(TriggerKeys.isSupported("RANDOM_KEY"))
    }
}
