package com.example.power_remapper_app_new

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.WindowManager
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
 * activity is resumed/focused and run the shortcut after the phone is unlocked.
 */
class AssistActivity : Activity() {
    companion object {
        const val TAG = "AssistActivity"
        const val EXTRA_SHORTCUT_JSON = "shortcut_json"
        const val EXTRA_SOURCE = "source"
        private const val FOCUSED_DISPATCH_DELAY_MS = 40L
        // Fallback when the window never reports focus (some OEM lock screens).
        private const val FALLBACK_DISPATCH_DELAY_MS = 250L
        private const val DISMISS_RETRY_MS = 150L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var dispatched = false
    private var resumed = false
    private var dismissAttempts = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
        Log.i(
            TAG,
            "Assist invoked: ${intent?.action} explicit=" +
                "${!intent?.getStringExtra(EXTRA_SHORTCUT_JSON).isNullOrEmpty()}"
        )
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        // Wait briefly for the window to be focused/visible before asking
        // the keyguard to dismiss; fall back to a timer if focus never comes.
        handler.postDelayed({ dispatch() }, FALLBACK_DISPATCH_DELAY_MS)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && resumed) {
            handler.postDelayed({ dispatch() }, FOCUSED_DISPATCH_DELAY_MS)
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    private fun dispatch() {
        if (dispatched) return
        dispatched = true
        handler.removeCallbacksAndMessages(null)
        val raw = intent?.getStringExtra(EXTRA_SHORTCUT_JSON)
        if (!raw.isNullOrEmpty()) {
            val source = intent?.getStringExtra(EXTRA_SOURCE) ?: "Locked shortcut"
            runExplicit(raw, source)
        } else {
            runImplicit()
        }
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
                            // Some OEMs report an error before the activity is
                            // fully attached; retry once, then run best-effort.
                            if (dismissAttempts == 0) {
                                dismissAttempts++
                                handler.postDelayed({
                                    if (!isFinishing && !isDestroyed) {
                                        requestDismissAndRun(keyguard, shortcut, source)
                                    }
                                }, DISMISS_RETRY_MS)
                            } else {
                                ActionExecutor.execute(applicationContext, shortcut, "$source (locked)")
                                finish()
                            }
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

    private fun requestDismissAndRun(
        keyguard: KeyguardManager,
        shortcut: ShortcutConfig,
        source: String,
    ) {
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
            Log.e(TAG, "requestDismissKeyguard retry failed", e)
            ActionExecutor.execute(applicationContext, shortcut, "$source (Assist)")
            finish()
        }
    }
}
