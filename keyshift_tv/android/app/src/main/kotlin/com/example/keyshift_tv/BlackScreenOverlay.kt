package com.example.keyshift_tv

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager

/**
 * Full-screen black overlay drawn by the accessibility service over the
 * currently focused app, without launching an Activity or switching apps.
 *
 * Uses TYPE_ACCESSIBILITY_OVERLAY (granted to accessibility services, no
 * SYSTEM_ALERT_WINDOW permission needed) and is neither focusable nor
 * touchable, so the underlying app stays alive and receives normal input.
 * Any remote button dismisses it immediately.
 */
object BlackScreenOverlay {
    private const val TAG = "BlackScreenOverlay"

    @Volatile
    var isShown: Boolean = false
        private set

    private var windowManager: WindowManager? = null
    private var view: View? = null

    @Synchronized
    fun show(service: AccessibilityService): Boolean {
        if (isShown) return true
        return try {
            val wm = service.getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val blackView = View(service).apply {
                setBackgroundColor(Color.BLACK)
                keepScreenOn = true
            }
            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_FULLSCREEN,
                PixelFormat.OPAQUE,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
            }
            wm.addView(blackView, params)
            windowManager = wm
            view = blackView
            isShown = true
            Log.i(TAG, "Black screen overlay shown over current app")
            true
        } catch (e: Exception) {
            Log.e(TAG, "Failed to show black screen overlay", e)
            false
        }
    }

    @Synchronized
    fun dismiss(): Boolean {
        if (!isShown) return false
        try {
            windowManager?.removeViewImmediate(view)
        } catch (e: Exception) {
            Log.w(TAG, "Failed to remove black screen overlay", e)
        }
        windowManager = null
        view = null
        isShown = false
        Log.i(TAG, "Black screen overlay dismissed")
        return true
    }
}
