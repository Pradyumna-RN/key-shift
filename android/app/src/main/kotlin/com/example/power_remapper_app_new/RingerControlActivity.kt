package com.example.power_remapper_app_new

import android.app.Activity
import android.os.Bundle

/**
 * Transparent foreground activity used to apply ringer/volume changes.
 *
 * Android 17 background audio hardening silently ignores
 * AudioManager.setRingerMode() and adjustStreamVolume() when called from a
 * background service. Running them while this activity is visible bypasses
 * that restriction. No content view is set, so the activity's window stays
 * invisible and does not flash the underlying screen.
 */
class RingerControlActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val action = intent?.getStringExtra(EXTRA_ACTION).orEmpty()
        val param = intent?.getStringExtra(EXTRA_PARAM)
        // Keep the window fully transparent: no content view, no dimming.
        window.setBackgroundDrawable(null)
        window.setDimAmount(0f)
        window.decorView.post {
            ActionExecutor.applyRingerAction(this, action, param)
            finish()
        }
    }

    companion object {
        const val EXTRA_ACTION = "ringer_action"
        const val EXTRA_PARAM = "ringer_param"
    }
}
