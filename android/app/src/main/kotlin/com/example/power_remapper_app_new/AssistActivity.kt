package com.example.power_remapper_app_new

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONObject

/**
 * Transparent Activity used for two paths:
 *
 *  1. Explicit locked-screen shortcut: [ActionExecutor.executeRespectingLock]
 *     launches it with [EXTRA_SHORTCUT_JSON] and [EXTRA_SOURCE] when the
 *     device is locked and the action needs an unlocked UI (open app, URL…).
 *  2. Implicit assistant launch (ACTION_ASSIST / ACTION_VOICE_COMMAND) from
 *     the power-button long-press path.
 *
 * showWhenLocked/turnScreenOn lets it run on the lock screen. Locked-friendly
 * actions execute immediately; UI actions request keyguard dismissal once the
 * activity is resumed and run the shortcut after the phone is unlocked.
 */
class AssistActivity : Activity() {
    companion object {
        const val TAG = "AssistActivity"
        const val EXTRA_SHORTCUT_JSON = "shortcut_json"
        const val EXTRA_SOURCE = "source"
        private const val EXPLICIT_PROMPT_DELAY_MS = 30L
        private const val IMPLICIT_PROMPT_DELAY_MS = 40L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var dispatched = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Log.i(TAG, "Assist invoked: ${intent?.action} explicit=${!intent?.getStringExtra(EXTRA_SHORTCUT_JSON).isNullOrEmpty()}")
    }

    override fun onResume() {
        super.onResume()
        if (dispatched) return
        dispatched = true
        val raw = intent?.getStringExtra(EXTRA_SHORTCUT_JSON)
        if (!raw.isNullOrEmpty()) {
            val source = intent?.getStringExtra(EXTRA_SOURCE) ?: "Locked shortcut"
            handler.postDelayed({ runExplicit(raw, source) }, EXPLICIT_PROMPT_DELAY_MS)
        } else {
            handler.postDelayed({ runImplicit() }, IMPLICIT_PROMPT_DELAY_MS)
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    private fun runExplicit(raw: String, source: String) {
        val shortcut = try {
            ShortcutConfig.fromJson(JSONObject(raw))
        } catch (e: Exception) {
            Log.e(TAG, "Bad shortcut json", e)
            null
        }
        if (shortcut == null) {
            finish()
            return
        }
        runWithLock(shortcut, source)
    }

    private fun runImplicit() {
        try {
            val shortcut = ActionExecutor.findPowerLongPressShortcut(this)
            if (shortcut == null) {
                ActionExecutor.executePowerLongPress(this, "Long-press power (Assist)")
                finish()
                return
            }
            runWithLock(shortcut, "Long-press power (Assist)")
        } catch (e: Exception) {
            Log.e(TAG, "Error in AssistActivity", e)
            finish()
        }
    }

    private fun runWithLock(shortcut: ShortcutConfig, source: String) {
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val locked = keyguard?.isKeyguardLocked == true
        if (!locked || !ActionExecutor.needsUnlock(shortcut.action)) {
            ActionExecutor.execute(applicationContext, shortcut, source)
            finish()
            return
        }

        // On Android O+ ask the user to unlock once, then run the action.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard != null) {
            try {
                keyguard.requestDismissKeyguard(
                    this,
                    object : KeyguardManager.KeyguardDismissCallback() {
                        override fun onDismissSucceeded() {
                            ActionExecutor.execute(applicationContext, shortcut, "$source (unlocked)")
                            finish()
                        }

                        override fun onDismissCancelled() {
                            finish()
                        }

                        override fun onDismissError() {
                            ActionExecutor.execute(applicationContext, shortcut, "$source (locked)")
                            finish()
                        }
                    }
                )
            } catch (e: Exception) {
                Log.e(TAG, "requestDismissKeyguard failed", e)
                ActionExecutor.execute(applicationContext, shortcut, "$source (Assist)")
                finish()
            }
        } else {
            ActionExecutor.execute(applicationContext, shortcut, source)
            finish()
        }
    }
}
