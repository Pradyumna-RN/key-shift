package com.example.power_remapper_app_new

import android.app.Activity
import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import android.view.accessibility.AccessibilityWindowInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout

/**
 * Transparent foreground helper for keyboard actions.
 *
 * InputMethodManager ignores show/hide/picker requests coming from a
 * background accessibility service because there is no focused window token.
 * Launching this activity gives IME calls a real window and a focused field.
 */
class KeyboardControlActivity : Activity() {

    companion object {
        const val EXTRA_MODE = "mode"
        const val MODE_TOGGLE = "toggle"
        const val MODE_SHOW = "show"
        const val MODE_HIDE = "hide"
        const val MODE_SWITCH = "switch"
        const val MODE_CYCLE_LANGUAGE = "cycle_language"
        const val MODE_CYCLE_KEYBOARDS = "cycle_keyboards"

        fun resultLabel(mode: String?): String = when (mode) {
            MODE_SHOW -> "Keyboard shown"
            MODE_HIDE -> "Keyboard hidden"
            MODE_TOGGLE -> "Keyboard toggled"
            MODE_SWITCH -> "Opened keyboard picker"
            MODE_CYCLE_LANGUAGE -> "Keyboard language switched"
            MODE_CYCLE_KEYBOARDS -> "Switched keyboard"
            else -> "Keyboard action requested"
        }
    }

    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val mode = intent?.getStringExtra(EXTRA_MODE) ?: MODE_TOGGLE
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        val field = EditText(this).apply {
            isFocusable = true
            isFocusableInTouchMode = true
        }
        val container = FrameLayout(this).apply {
            setBackgroundColor(android.graphics.Color.TRANSPARENT)
            addView(field, FrameLayout.LayoutParams(1, 1))
        }
        setContentView(container)
        window.setDimAmount(0f)
        window.setBackgroundDrawable(null)
        window.addFlags(WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL)
        field.requestFocus()

        // Wait one frame so the window token is attached before calling IME.
        container.post {
            when (mode) {
                MODE_HIDE -> {
                    imm?.hideSoftInputFromWindow(field.windowToken, 0)
                    finishSoon(200L)
                }
                MODE_SHOW -> {
                    imm?.toggleSoftInput(InputMethodManager.SHOW_FORCED, 0)
                    // Keep the window alive while the keyboard is shown:
                    // finishing the IME target window dismisses the keyboard.
                    finishSoon(60_000L)
                }
                MODE_TOGGLE -> {
                    if (isKeyboardVisible()) {
                        imm?.hideSoftInputFromWindow(field.windowToken, 0)
                        finishSoon(200L)
                    } else {
                        imm?.toggleSoftInput(InputMethodManager.SHOW_FORCED, 0)
                        finishSoon(60_000L)
                    }
                }
                MODE_SWITCH -> {
                    runCatching { imm?.showInputMethodPicker() }
                    finishSoon(500L)
                }
                MODE_CYCLE_LANGUAGE -> {
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {
                        runCatching { imm?.switchToNextInputMethod(field.windowToken, true) }
                    } else {
                        runCatching { imm?.showInputMethodPicker() }
                    }
                    finishSoon(500L)
                }
                MODE_CYCLE_KEYBOARDS -> {
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {
                        runCatching { imm?.switchToNextInputMethod(field.windowToken, false) }
                    } else {
                        runCatching { imm?.showInputMethodPicker() }
                    }
                    finishSoon(500L)
                }
                else -> finishSoon(200L)
            }
        }
    }

    private fun isKeyboardVisible(): Boolean {
        val service = ActionExecutor.accessibilityService ?: return false
        return runCatching {
            service.windows.orEmpty().any { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD }
        }.getOrDefault(false)
    }

    private fun finishSoon(delayMs: Long) {
        handler.postDelayed({ if (!isFinishing) finish() }, delayMs)
    }

    @Suppress("MissingSuperCall", "DEPRECATION")
    override fun onBackPressed() {
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        currentFocus?.let { imm?.hideSoftInputFromWindow(it.windowToken, 0) }
        super.onBackPressed()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
