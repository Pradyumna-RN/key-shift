package com.example.power_remapper_app_new

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import org.lsposed.hiddenapibypass.HiddenApiBypass

/**
 * Direct Circle to Search trigger, mirroring exactly how MiCTS
 * (com.parallelc.micts) invokes it when its main activity is launched:
 *
 *  - Bundle: invocation_time_ms + omni.entry_point = 1
 *  - IVoiceInteractionManagerService.showSessionFromSession(null, bundle, 7)
 *    on Android < 14, and the 4-arg overload with a caller string on
 *    Android 14+ (UPSIDE_DOWN_CAKE).
 *
 * The call returns a Boolean: only `true` means Circle to Search was
 * actually shown. The previous implementation ignored the return value
 * and reported success whenever reflection didn't throw, and also fired
 * two invented intents ("...overlay.trigger.TRIGGER", SHOW_OMNI broadcast)
 * that don't exist on any device — those false positives hid real failures.
 *
 * Preconditions for this to succeed (same as MiCTS):
 *  - The Google app (com.google.android.googlequicksearchbox) is recent.
 *  - Google is set as the default Digital Assistant app.
 */
@SuppressLint("PrivateApi")
object CircleToSearchTrigger {

    private const val TAG = "CircleToSearchTrigger"
    const val GOOGLE_PACKAGE = "com.google.android.googlequicksearchbox"
    const val MICTS_PACKAGE = "com.parallelc.micts"

    fun trigger(context: Context): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                runCatching { HiddenApiBypass.addHiddenApiExemptions("") }
            }

            val bundle = Bundle().apply {
                putLong("invocation_time_ms", SystemClock.elapsedRealtime())
                putInt("omni.entry_point", 1)
            }

            val iVimsClass =
                Class.forName("com.android.internal.app.IVoiceInteractionManagerService")
            val binder = Class.forName("android.os.ServiceManager")
                .getMethod("getService", String::class.java)
                .invoke(null, "voiceinteraction") as? IBinder
                ?: run {
                    Log.w(TAG, "voiceinteraction service not found")
                    return false
                }
            val vims = Class.forName(
                "com.android.internal.app.IVoiceInteractionManagerService\$Stub"
            ).getMethod("asInterface", IBinder::class.java).invoke(null, binder)
                ?: run {
                    Log.w(TAG, "IVoiceInteractionManagerService.asInterface returned null")
                    return false
                }

            val result: Any? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                HiddenApiBypass.invoke(
                    iVimsClass, vims, "showSessionFromSession",
                    null, bundle, 7, "hyperOS_home"
                )
            } else {
                HiddenApiBypass.invoke(
                    iVimsClass, vims, "showSessionFromSession",
                    null, bundle, 7
                )
            }

            val ok = (result as? Boolean) == true
            Log.i(TAG, "showSessionFromSession returned: $result (success=$ok)")
            ok
        } catch (e: Exception) {
            Log.w(TAG, "Direct CTS trigger failed: ${e.javaClass.simpleName}: ${e.message}")
            false
        }
    }
}
