package com.example.power_remapper_app_new

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log

/**
 * Transparent Activity invoked by Android's ACTION_ASSIST or
 * ACTION_VOICE_COMMAND — the routes OriginOS/iQOO uses when "press and hold
 * power button" is set to the default Assistant.
 *
 * showWhenLocked/turnScreenOn lets it run on the lock screen:
 *  - Ringer shortcuts (vibrate / silent / ring / cycle) execute immediately
 *    while locked.
 *  - Actions that need UI (open app, screenshot) request keyguard dismissal
 *    and run once the phone is unlocked.
 */
class AssistActivity : Activity() {
    companion object {
        const val TAG = "AssistActivity"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Log.i(TAG, "Assist invoked: ${intent?.action}")
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                val shortcut = ActionExecutor.findPowerLongPressShortcut(this)
                if (shortcut == null) {
                    ActionExecutor.executePowerLongPress(this, "Long-press power (Assist)")
                    finish()
                    return@postDelayed
                }
                val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                val locked = keyguard?.isKeyguardLocked == true
                if (!locked || !ActionExecutor.needsUnlock(shortcut.action)) {
                    ActionExecutor.execute(this, shortcut, "Long-press power (Assist)")
                    finish()
                    return@postDelayed
                }

                // On Android O+ we can ask the user to unlock once, then run.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard != null) {
                    keyguard.requestDismissKeyguard(
                        this,
                        object : KeyguardManager.KeyguardDismissCallback() {
                            override fun onDismissSucceeded() {
                                ActionExecutor.execute(this@AssistActivity, shortcut, "Long-press power (unlocked)")
                                finish()
                            }

                            override fun onDismissCancelled() {
                                finish()
                            }

                            override fun onDismissError() {
                                ActionExecutor.execute(this@AssistActivity, shortcut, "Long-press power (locked)")
                                finish()
                            }
                        }
                    )
                } else {
                    ActionExecutor.execute(this, shortcut, "Long-press power (Assist)")
                    finish()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error in AssistActivity", e)
                finish()
            }
        }, 150)
    }
}
