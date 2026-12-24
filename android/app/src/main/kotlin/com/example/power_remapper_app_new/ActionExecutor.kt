package com.example.power_remapper_app_new

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.input.InputManager
import android.media.AudioManager
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import android.view.inputmethod.InputMethodManager
import android.widget.Toast
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Executes any action defined in [ActionCatalog]. */
object ActionExecutor {

    private const val TAG = "ActionExecutor"
    private const val KEY_TORCH_ON = "torch_on"
    private const val KEY_TORCH_LEVEL = "torch_level"
    private const val KEY_VARIABLES = "variables_json"
    const val KEY_VIBRATE_ON_TRIGGER = "vibrate_on_trigger"

    @Volatile
    var accessibilityService: PowerButtonAccessibilityService? = null

    @Volatile
    private var lastExecuteMs = 0L

    private val mainHandler = Handler(Looper.getMainLooper())

    fun execute(context: Context, shortcut: ShortcutConfig, source: String): String {
        val nowMs = android.os.SystemClock.elapsedRealtime()
        if (nowMs - lastExecuteMs < 300L) {
            Log.i(TAG, "Ignoring $source — previous shortcut just ran")
            return "Ignored (cooldown)"
        }
        lastExecuteMs = nowMs

        val detail = try {
            runAction(context, shortcut)
        } catch (e: Exception) {
            Log.e(TAG, "Action ${shortcut.action} failed", e)
            "FAILED (${e.javaClass.simpleName}: ${e.message})"
        }

        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        val debug = context.getSharedPreferences(
            PowerButtonAccessibilityService.DEBUG_PREFS, Context.MODE_PRIVATE
        )
        debug.edit()
            .putString("last_action_status", "${shortcut.name} ($source) -> $detail at $timeStr")
            .putInt("trigger_count", debug.getInt("trigger_count", 0) + 1)
            .apply()

        // Optional haptic confirmation: one short pulse on success,
        // a longer pulse when the action failed.
        val prefs = context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_VIBRATE_ON_TRIGGER, false)) {
            val success = !detail.startsWith("FAILED") && !detail.startsWith("Ignored")
            vibrateConfirmation(context, success)
        }

        Log.i(TAG, "${shortcut.name} [$source] -> $detail")
        return detail
    }

    private fun vibrateConfirmation(context: Context, success: Boolean) {
        try {
            val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val effect = if (success) {
                    VibrationEffect.createOneShot(45, VibrationEffect.DEFAULT_AMPLITUDE)
                } else {
                    VibrationEffect.createWaveform(longArrayOf(0, 60, 90, 60), -1)
                }
                vibrator.vibrate(effect)
            } else {
                @Suppress("DEPRECATION")
                if (success) {
                    vibrator.vibrate(45L)
                } else {
                    vibrator.vibrate(longArrayOf(0, 60, 90, 60), -1)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Vibrate confirmation failed", e)
        }
    }

    private fun runAction(context: Context, s: ShortcutConfig): String {
        val p = s.param
        val pkg = s.packageName
        return when (s.action) {
            // ── Apps ──────────────────────────────────────────────────
            ShortcutActions.OPEN_APP -> openThisApp(context)
            ShortcutActions.LAUNCH_APP ->
                if (pkg.isNullOrEmpty()) openThisApp(context)
                else if (launchPackage(context, pkg)) "Launched $pkg" else "FAILED to launch $pkg"
            ShortcutActions.LAUNCH_APP_SHORTCUT -> {
                val intent = if (!p.isNullOrEmpty()) Intent(p) else Intent(Intent.ACTION_MAIN)
                if (!pkg.isNullOrEmpty()) intent.setPackage(pkg)
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (launchIntent(context, intent)) "Launched app shortcut" else "FAILED to launch shortcut"
            }
            ShortcutActions.OPEN_URL -> {
                val url = p ?: return "No URL configured"
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (launchIntent(context, intent)) "Opened $url" else "FAILED to open URL"
            }
            ShortcutActions.SEND_INTENT -> {
                val action = p ?: return "No intent action configured"
                val intent = Intent(action)
                if (!pkg.isNullOrEmpty()) intent.setPackage(pkg)
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (launchIntent(context, intent)) "Sent $action" else "FAILED to send intent"
            }
            ShortcutActions.LAUNCH_VOICE_ASSISTANT ->
                if (launchIntent(context, Intent("android.intent.action.VOICE_ASSIST").apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    })) "Voice assistant launched" else "FAILED to launch voice assistant"
            ShortcutActions.LAUNCH_DEVICE_ASSISTANT ->
                if (launchIntent(context, Intent(Intent.ACTION_ASSIST).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    })) "Device assistant launched" else "FAILED to launch assistant"
            ShortcutActions.OPEN_CAMERA -> {
                val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                val fallback = Intent(Intent.ACTION_MAIN).apply {
                    addCategory("android.intent.category.APP_CAMERA")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (launchIntent(context, intent) || launchIntent(context, fallback))
                    "Camera opened" else "FAILED to open camera"
            }
            ShortcutActions.OPEN_SETTINGS ->
                if (launchIntent(context, Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)))
                    "Settings opened" else "FAILED to open settings"

            // ── Navigation ────────────────────────────────────────────
            ShortcutActions.EXPAND_NOTIFICATIONS -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_NOTIFICATIONS, "Expanded notifications"
            )
            ShortcutActions.TOGGLE_NOTIFICATIONS -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE, "Toggled notifications"
            )
            ShortcutActions.EXPAND_QUICK_SETTINGS -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_QUICK_SETTINGS, "Expanded quick settings"
            )
            ShortcutActions.TOGGLE_QUICK_SETTINGS -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_QUICK_SETTINGS, "Toggled quick settings"
            )
            ShortcutActions.GO_BACK -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_BACK, "Went back"
            )
            ShortcutActions.GO_HOME -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_HOME, "Went home"
            )
            ShortcutActions.OPEN_RECENTS -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_RECENTS, "Opened recents"
            )
            ShortcutActions.GO_LAST_APP -> {
                globalAction(AccessibilityServiceConst.GLOBAL_ACTION_RECENTS, "Opening last app")
                mainHandler.postDelayed({
                    globalAction(AccessibilityServiceConst.GLOBAL_ACTION_RECENTS, "Switched to last app")
                }, 220)
                "Switching to last app"
            }

            // ── Flashlight ────────────────────────────────────────────
            ShortcutActions.FLASHLIGHT_TOGGLE -> toggleFlashlight(context, null)
            ShortcutActions.FLASHLIGHT_ON -> toggleFlashlight(context, true)
            ShortcutActions.FLASHLIGHT_OFF -> toggleFlashlight(context, false)
            ShortcutActions.FLASHLIGHT_BRIGHTNESS -> cycleFlashlightBrightness(context)

            // ── Volume ────────────────────────────────────────────────
            ShortcutActions.VOLUME_UP -> adjustVolume(context, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI, "Volume up")
            ShortcutActions.VOLUME_DOWN -> adjustVolume(context, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI, "Volume down")
            ShortcutActions.SHOW_VOLUME_DIALOG -> adjustVolume(context, AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI, "Volume dialog")
            ShortcutActions.INCREASE_STREAM -> adjustVolume(context, AudioManager.ADJUST_RAISE, 0, "Stream increased")
            ShortcutActions.DECREASE_STREAM -> adjustVolume(context, AudioManager.ADJUST_LOWER, 0, "Stream decreased")
            ShortcutActions.CYCLE_RINGER -> cycleRinger(context, 3)
            ShortcutActions.CYCLE_RINGER_NORMAL_VIBRATE -> cycleRinger(context, 2)
            ShortcutActions.RINGER_VIBRATE -> setRingerMode(context, AudioManager.RINGER_MODE_VIBRATE, "Vibrate")
            ShortcutActions.RINGER_RING -> setRingerMode(context, AudioManager.RINGER_MODE_NORMAL, "Ring")
            ShortcutActions.RINGER_SILENT -> setRingerMode(context, AudioManager.RINGER_MODE_SILENT, "Silent")
            ShortcutActions.CHANGE_RINGER -> {
                val mode = when (p?.lowercase()?.trim()) {
                    "vibrate" -> AudioManager.RINGER_MODE_VIBRATE to "Vibrate"
                    "silent", "mute" -> AudioManager.RINGER_MODE_SILENT to "Silent"
                    else -> AudioManager.RINGER_MODE_NORMAL to "Ring"
                }
                setRingerMode(context, mode.first, mode.second)
            }
            ShortcutActions.UNMUTE_VOLUME -> adjustVolume(context, AudioManager.ADJUST_UNMUTE, AudioManager.FLAG_SHOW_UI, "Unmuted")
            ShortcutActions.MUTE_VOLUME -> adjustVolume(context, AudioManager.ADJUST_MUTE, AudioManager.FLAG_SHOW_UI, "Muted")
            ShortcutActions.TOGGLE_MUTE -> adjustVolume(context, AudioManager.ADJUST_TOGGLE_MUTE, AudioManager.FLAG_SHOW_UI, "Toggled mute")
            ShortcutActions.MUTE_MIC -> setMicMute(context, true)
            ShortcutActions.UNMUTE_MIC -> setMicMute(context, false)
            ShortcutActions.TOGGLE_MUTE_MIC -> {
                val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                setMicMute(context, !(audio?.isMicrophoneMute ?: false))
            }

            // ── Display ───────────────────────────────────────────────
            ShortcutActions.SCREENSHOT -> takeScreenshot(context)
            ShortcutActions.CIRCLE_TO_SEARCH -> triggerCircleToSearch(context)

            // ── Media ─────────────────────────────────────────────────
            ShortcutActions.PLAY_SOUND -> {
                runCatching {
                    val tone = ToneGenerator(AudioManager.STREAM_MUSIC, 80)
                    tone.startTone(ToneGenerator.TONE_PROP_BEEP, 150)
                }
                "Played sound"
            }
            ShortcutActions.MEDIA_PAUSE -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PAUSE, null)
            ShortcutActions.MEDIA_PAUSE_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PAUSE, pkg)
            ShortcutActions.MEDIA_RESUME -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY, null)
            ShortcutActions.MEDIA_RESUME_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY, pkg)
            ShortcutActions.MEDIA_PLAY_PAUSE -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, null)
            ShortcutActions.MEDIA_PLAY_PAUSE_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, pkg)
            ShortcutActions.MEDIA_NEXT -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, null)
            ShortcutActions.MEDIA_NEXT_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, pkg)
            ShortcutActions.MEDIA_PREVIOUS -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, null)
            ShortcutActions.MEDIA_PREVIOUS_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, pkg)
            ShortcutActions.MEDIA_FAST_FORWARD -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, null)
            ShortcutActions.MEDIA_FAST_FORWARD_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, pkg)
            ShortcutActions.MEDIA_REWIND -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_REWIND, null)
            ShortcutActions.MEDIA_REWIND_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_REWIND, pkg)
            ShortcutActions.MEDIA_STOP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_STOP, null)
            ShortcutActions.MEDIA_STOP_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_STOP, pkg)
            ShortcutActions.MEDIA_STEP_FORWARD -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, null)
            ShortcutActions.MEDIA_STEP_FORWARD_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, pkg)
            ShortcutActions.MEDIA_STEP_BACKWARD -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, null)
            ShortcutActions.MEDIA_STEP_BACKWARD_APP -> mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, pkg)

            // ── Interface ─────────────────────────────────────────────
            ShortcutActions.LOCK_DEVICE -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_LOCK_SCREEN, "Device locked"
            )
            ShortcutActions.SLEEP_WAKE -> {
                val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                if (pm?.isInteractive == true) {
                    globalAction(AccessibilityServiceConst.GLOBAL_ACTION_LOCK_SCREEN, "Device slept")
                } else {
                    wakeScreen(context)
                    "Device woke"
                }
            }
            ShortcutActions.SECURE_LOCK -> {
                val ok = globalAction(AccessibilityServiceConst.GLOBAL_ACTION_LOCK_SCREEN, "Secure lock")
                ok
            }

            // ── Keyboard ─────────────────────────────────────────────
            ShortcutActions.CUT -> ctrlKey(KeyEvent.KEYCODE_X, "Cut")
            ShortcutActions.COPY -> ctrlKey(KeyEvent.KEYCODE_C, "Copy")
            ShortcutActions.PASTE -> ctrlKey(KeyEvent.KEYCODE_V, "Paste")
            ShortcutActions.SELECT_ALL -> ctrlKey(KeyEvent.KEYCODE_A, "Select all")
            ShortcutActions.SELECT_WORD -> selectWordKey("Select word")
            ShortcutActions.MOVE_CURSOR -> injectKey(KeyEvent.KEYCODE_DPAD_RIGHT, 0, "Moved cursor")
            ShortcutActions.KEYBOARD_ENTER -> injectKey(KeyEvent.KEYCODE_ENTER, 0, "Enter/send")
            ShortcutActions.TOGGLE_KEYBOARD -> toggleKeyboard(context)
            ShortcutActions.SHOW_KEYBOARD -> keyboardVisibility(context, true)
            ShortcutActions.HIDE_KEYBOARD -> keyboardVisibility(context, false)
            ShortcutActions.SWITCH_KEYBOARD -> switchKeyboard(context)
            ShortcutActions.CYCLE_KEYBOARD_LANGUAGE -> ctrlKey(KeyEvent.KEYCODE_SPACE, "Keyboard language")
            ShortcutActions.CYCLE_KEYBOARDS -> switchKeyboard(context)

            // ── Phone ────────────────────────────────────────────────
            ShortcutActions.START_CALL -> {
                val number = p ?: return "No phone number configured"
                if (launchIntent(context, Intent(Intent.ACTION_DIAL, Uri.parse("tel:$number")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)))
                    "Dialing $number" else "FAILED to dial"
            }
            ShortcutActions.COMPOSE_SMS -> {
                val number = p ?: ""
                val uri = Uri.parse("smsto:$number")
                val intent = Intent(Intent.ACTION_SENDTO, uri).apply {
                    putExtra("sms_body", "")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (launchIntent(context, intent)) "Composing SMS" else "FAILED to compose SMS"
            }

            // ── Notifications ────────────────────────────────────────
            ShortcutActions.SHOW_MESSAGE -> {
                val msg = p ?: "KeyShift shortcut fired"
                mainHandler.post { Toast.makeText(context, msg, Toast.LENGTH_SHORT).show() }
                "Showed message"
            }
            ShortcutActions.VIBRATE -> {
                val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (vibrator == null) "No vibrator"
                else {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        vibrator.vibrate(VibrationEffect.createOneShot(220, VibrationEffect.DEFAULT_AMPLITUDE))
                    } else {
                        @Suppress("DEPRECATION") vibrator.vibrate(220)
                    }
                    "Vibrated"
                }
            }

            // ── Special & variables ──────────────────────────────────
            ShortcutActions.DO_NOTHING -> "Nothing (as configured)"
            ShortcutActions.SET_VARIABLE -> setVariable(context, p, false)
            ShortcutActions.MODIFY_VARIABLE -> setVariable(context, p, true)
            else -> "Unknown action: ${s.action}"
        }
    }

    // ── Helpers ─────────────────────────────────────────────────────────

    private object AccessibilityServiceConst {
        const val GLOBAL_ACTION_BACK = 1
        const val GLOBAL_ACTION_HOME = 2
        const val GLOBAL_ACTION_RECENTS = 3
        const val GLOBAL_ACTION_NOTIFICATIONS = 4
        const val GLOBAL_ACTION_QUICK_SETTINGS = 5
        const val GLOBAL_ACTION_LOCK_SCREEN = 8
        const val GLOBAL_ACTION_TAKE_SCREENSHOT = 9
        const val GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE = 15
    }

    private fun globalAction(action: Int, okLabel: String): String {
        val service = accessibilityService ?: return "FAILED: accessibility service not bound"
        return if (service.performGlobalAction(action)) okLabel else "FAILED: global action refused"
    }

    private fun openThisApp(context: Context): String {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return if (launchIntent(context, intent)) "Opened KeyShift" else "FAILED to open KeyShift"
    }

    private fun takeScreenshot(context: Context): String {
        val service = accessibilityService
        if (service != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return try {
                if (service.performGlobalAction(AccessibilityServiceConst.GLOBAL_ACTION_TAKE_SCREENSHOT))
                    "Screenshot taken" else "Screenshot FAILED (global action refused)"
            } catch (e: Exception) {
                "Screenshot FAILED: ${e.message}"
            }
        }
        return if (launchIntent(context, Intent("android.intent.action.SCREENSHOT")))
            "Screenshot broadcast sent" else "Screenshot FAILED: accessibility service not bound"
    }

    private fun adjustVolume(
        context: Context, direction: Int, flags: Int, label: String
    ): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, flags)
        return label
    }

    private fun setMicMute(context: Context, mute: Boolean): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        audio.isMicrophoneMute = mute
        return if (mute) "Microphone muted" else "Microphone unmuted"
    }

    private fun setRingerMode(context: Context, mode: Int, label: String): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        audio.setRingerMode(mode)
        if (mode != AudioManager.RINGER_MODE_SILENT && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (nm != null && Settings.Global.getInt(context.contentResolver, "zen_mode", 0) != 0 &&
                nm.isNotificationPolicyAccessGranted
            ) {
                runCatching { nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALL) }
            }
        }
        return "$label mode set"
    }

    private fun cycleRinger(context: Context, count: Int): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        // Ordered cycle: Ring -> Vibrate -> Silent (only the first [count] modes).
        val modes = intArrayOf(
            AudioManager.RINGER_MODE_NORMAL,
            AudioManager.RINGER_MODE_VIBRATE,
            AudioManager.RINGER_MODE_SILENT,
        ).take(count)
        val current = audio.ringerMode
        val idx = modes.indexOf(current)
        val next = modes[(idx + 1) % modes.size]
        val label = when (next) {
            AudioManager.RINGER_MODE_VIBRATE -> "Vibrate"
            AudioManager.RINGER_MODE_SILENT -> "Silent"
            else -> "Ring"
        }
        return setRingerMode(context, next, "$label (cycled)")
    }

    private fun toggleFlashlight(context: Context, force: Boolean?): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return "Flashlight needs Android 6+"
        val cm = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager
            ?: return "No camera service"
        val cameraId = cm.cameraIdList.firstOrNull { id ->
            runCatching {
                cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            }.getOrDefault(false)
        } ?: return "No flash unit"
        val prefs = context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
        val newState = force ?: !prefs.getBoolean(KEY_TORCH_ON, false)
        return try {
            cm.setTorchMode(cameraId, newState)
            prefs.edit().putBoolean(KEY_TORCH_ON, newState).apply()
            if (newState) "Flashlight ON" else "Flashlight OFF"
        } catch (e: Exception) {
            "FAILED to toggle flashlight: ${e.message}"
        }
    }

    private fun cycleFlashlightBrightness(context: Context): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return toggleFlashlight(context, null)
        }
        val cm = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return "No camera service"
        val cameraId = cm.cameraIdList.firstOrNull { id ->
            runCatching {
                val c = cm.getCameraCharacteristics(id)
                c.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true &&
                    (c.get(CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL) ?: 1) > 1
            }.getOrDefault(false)
        } ?: return toggleFlashlight(context, null)
        return try {
            val prefs = context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
            val max = cm.getCameraCharacteristics(cameraId)
                .get(CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL) ?: 1
            val next = (prefs.getInt(KEY_TORCH_LEVEL, 0) % max) + 1
            cm.turnOnTorchWithStrengthLevel(cameraId, next)
            prefs.edit().putInt(KEY_TORCH_LEVEL, next).putBoolean(KEY_TORCH_ON, true).apply()
            "Flashlight level $next/$max"
        } catch (e: Exception) {
            toggleFlashlight(context, null)
        }
    }

    private fun mediaKey(context: Context, keyCode: Int, pkg: String?): String {
        val keyDown = KeyEvent(KeyEvent.ACTION_DOWN, keyCode)
        val keyUp = KeyEvent(KeyEvent.ACTION_UP, keyCode)
        if (!pkg.isNullOrEmpty()) {
            val sm = context.getSystemService(Context.MEDIA_SESSION_SERVICE) as? MediaSessionManager
            val service = accessibilityService
            if (sm != null && service != null) {
                val controllers = runCatching {
                    sm.getActiveSessions(ComponentName(context, PowerButtonAccessibilityService::class.java))
                }.getOrDefault(emptyList())
                val target = controllers.firstOrNull { it.packageName == pkg }
                if (target != null) {
                    target.dispatchMediaButtonEvent(keyDown)
                    target.dispatchMediaButtonEvent(keyUp)
                    return "Media key sent to $pkg"
                }
            }
            return "No active media session for $pkg"
        }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (audio != null) {
            audio.dispatchMediaKeyEvent(keyDown)
            audio.dispatchMediaKeyEvent(keyUp)
            return "Media key dispatched"
        }
        return "Audio service unavailable"
    }

    @SuppressLint("PrivateApi")
    private fun injectKey(keyCode: Int, meta: Int, label: String): String {
        return try {
            val im = Class.forName("android.hardware.input.InputManager")
            val instance = im.getMethod("getInstance").invoke(null)
            val down = KeyEvent(0, 0, KeyEvent.ACTION_DOWN, keyCode, 0, meta)
            val up = KeyEvent(0, 0, KeyEvent.ACTION_UP, keyCode, 0, meta)
            val inject = im.getMethod("injectInputEvent", android.view.InputEvent::class.java, Int::class.javaPrimitiveType)
            org.lsposed.hiddenapibypass.HiddenApiBypass.invoke(im, instance, "injectInputEvent", down, 0)
            org.lsposed.hiddenapibypass.HiddenApiBypass.invoke(im, instance, "injectInputEvent", up, 0)
            label
        } catch (e: Exception) {
            "FAILED to inject key: ${e.message}"
        }
    }

    private fun ctrlKey(keyCode: Int, label: String): String =
        injectKey(keyCode, KeyEvent.META_CTRL_ON, label)

    private fun ctrlShiftKey(keyCode: Int, label: String): String =
        injectKey(keyCode, KeyEvent.META_CTRL_ON or KeyEvent.META_SHIFT_ON, label)

    private fun selectWordKey(label: String): String =
        injectKey(KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.META_CTRL_ON or KeyEvent.META_SHIFT_ON, label)

    private fun keyboardVisibility(context: Context, show: Boolean): String {
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            ?: return "No input method service"
        return try {
            if (show) {
                imm.toggleSoftInput(InputMethodManager.SHOW_FORCED, 0)
                "Keyboard shown"
            } else {
                imm.toggleSoftInput(InputMethodManager.HIDE_IMPLICIT_ONLY, 0)
                "Keyboard hidden"
            }
        } catch (e: Exception) {
            "FAILED: ${e.message}"
        }
    }

    private fun toggleKeyboard(context: Context): String {
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            ?: return "No input method service"
        imm.toggleSoftInput(0, 0)
        return "Keyboard toggled"
    }

    private fun switchKeyboard(context: Context): String {
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            ?: return "No input method service"
        runCatching { imm.showInputMethodPicker() }
        return "Opened keyboard picker"
    }

    private fun setVariable(context: Context, param: String?, modify: Boolean): String {
        if (param.isNullOrEmpty()) return "No variable specified (name=value)"
        val eq = param.indexOf('=')
        if (eq <= 0) return "Use name=value"
        val name = param.substring(0, eq).trim()
        val value = param.substring(eq + 1).trim()
        val prefs = context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
        val vars = JSONObject(prefs.getString(KEY_VARIABLES, "{}") ?: "{}")
        val result = if (modify) {
            val current = vars.optString(name, "0").toIntOrNull() ?: 0
            val delta = value.toIntOrNull() ?: 1
            (current + delta).toString().also { vars.put(name, it) }
        } else {
            vars.put(name, value)
            value
        }
        prefs.edit().putString(KEY_VARIABLES, vars.toString()).apply()
        return "$name = $result"
    }

    @Suppress("DEPRECATION")
    private fun wakeScreen(context: Context) {
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        val wl = pm.newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
            "KeyShift:Wake"
        )
        wl.setReferenceCounted(false)
        wl.acquire(3000)
    }

    // ── Assistant / power long-press ────────────────────────────────────

    fun findPowerLongPressShortcut(context: Context): ShortcutConfig? {
        val all = ShortcutStore.getShortcuts(context).filter { it.enabled }
        val recentVolumes = KeyActivityTracker.recentVolumeKeys(1200L)
        val powerChord = if (recentVolumes.isNotEmpty()) {
            all.filter {
                it.keys.contains(TriggerKeys.POWER) &&
                    it.mode == ShortcutModes.LONG_TOGETHER &&
                    (it.keys.toSet() - TriggerKeys.POWER) == recentVolumes
            }.maxByOrNull { it.keys.size }
        } else null
        val longPress = all.filter { it.mode == ShortcutModes.SINGLE_LONG }
        return powerChord
            ?: longPress.firstOrNull { it.keys.size == 1 && it.keys.first() == TriggerKeys.POWER }
            ?: longPress.singleOrNull()
    }

    fun executePowerLongPress(context: Context, source: String): String {
        val match = findPowerLongPressShortcut(context)
        return if (match != null) execute(context, match, source) else openThisApp(context)
    }

    /**
     * Actions that need an unlocked foreground UI (app launch, navigation,
     * keyboard injection, calls…). Everything else — flashlight, ringer,
     * vibrate, media controls, volume, screenshot, variables — runs directly
     * even while the phone is locked / screen is off.
     */
    private val kUnlockActions = setOf(
        ShortcutActions.OPEN_APP,
        ShortcutActions.LAUNCH_APP,
        ShortcutActions.LAUNCH_APP_SHORTCUT,
        ShortcutActions.OPEN_URL,
        ShortcutActions.SEND_INTENT,
        ShortcutActions.LAUNCH_VOICE_ASSISTANT,
        ShortcutActions.LAUNCH_DEVICE_ASSISTANT,
        ShortcutActions.OPEN_CAMERA,
        ShortcutActions.OPEN_SETTINGS,
        ShortcutActions.EXPAND_NOTIFICATIONS,
        ShortcutActions.TOGGLE_NOTIFICATIONS,
        ShortcutActions.EXPAND_QUICK_SETTINGS,
        ShortcutActions.TOGGLE_QUICK_SETTINGS,
        ShortcutActions.GO_BACK,
        ShortcutActions.GO_HOME,
        ShortcutActions.OPEN_RECENTS,
        ShortcutActions.GO_LAST_APP,
        ShortcutActions.CIRCLE_TO_SEARCH,
        ShortcutActions.CUT,
        ShortcutActions.COPY,
        ShortcutActions.PASTE,
        ShortcutActions.MOVE_CURSOR,
        ShortcutActions.SELECT_WORD,
        ShortcutActions.SELECT_ALL,
        ShortcutActions.TOGGLE_KEYBOARD,
        ShortcutActions.SHOW_KEYBOARD,
        ShortcutActions.HIDE_KEYBOARD,
        ShortcutActions.KEYBOARD_ENTER,
        ShortcutActions.SWITCH_KEYBOARD,
        ShortcutActions.CYCLE_KEYBOARD_LANGUAGE,
        ShortcutActions.CYCLE_KEYBOARDS,
        ShortcutActions.START_CALL,
        ShortcutActions.COMPOSE_SMS,
    )

    fun needsUnlock(action: String): Boolean = action in kUnlockActions

    /** Actions that cannot run while the display is off (need the screen on). */
    fun needsVisibleScreen(action: String): Boolean =
        action == ShortcutActions.SCREENSHOT || needsUnlock(action)

    private const val WAKE_BEFORE_ACTION_MS = 450L

    private fun isInteractive(context: Context): Boolean =
        (context.getSystemService(Context.POWER_SERVICE) as? PowerManager)?.isInteractive ?: true

    /**
     * Executes [shortcut] correctly in every lock / screen state:
     *  - Locked + UI action: routes through [AssistActivity] (showWhenLocked)
     *    to request keyguard dismissal, then runs after the phone unlocks.
     *  - Screen off + action that needs a visible screen (screenshot, or a UI
     *    action when no keyguard is showing): wakes the display first, then
     *    runs once it has settled.
     *  - Everything else (flashlight, ringer, media, vibrate, volume…): runs
     *    immediately without waking or unlocking.
     */
    fun executeRespectingLock(
        context: Context,
        shortcut: ShortcutConfig,
        source: String,
    ): String = executeRespectingLock(context, shortcut, source, allowWake = true)

    private fun executeRespectingLock(
        context: Context,
        shortcut: ShortcutConfig,
        source: String,
        allowWake: Boolean,
    ): String {
        val appContext = context.applicationContext
        val keyguard = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        if (keyguard?.isKeyguardLocked == true && needsUnlock(shortcut.action)) {
            val intent = Intent(context, AssistActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                putExtra(AssistActivity.EXTRA_SHORTCUT_JSON, shortcut.toJson().toString())
                putExtra(AssistActivity.EXTRA_SOURCE, source)
            }
            return if (launchIntent(context, intent)) {
                "Locked — waiting for unlock"
            } else {
                "FAILED to open unlock prompt"
            }
        }
        if (allowWake && !isInteractive(context) && needsVisibleScreen(shortcut.action)) {
            wakeScreen(appContext)
            mainHandler.postDelayed({
                if (!ShortcutStore.isPaused(appContext)) {
                    executeRespectingLock(
                        appContext,
                        shortcut,
                        "$source (screen woken)",
                        allowWake = false,
                    )
                }
            }, WAKE_BEFORE_ACTION_MS)
            return "Waking screen for ${shortcut.name}"
        }
        return execute(context, shortcut, source)
    }

    // ── Generic intent launch ───────────────────────────────────────────

    fun launchPackage(context: Context, pkg: String): Boolean {
        val intent = context.packageManager.getLaunchIntentForPackage(pkg) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return launchIntent(context, intent)
    }

    fun launchIntent(context: Context, intent: Intent): Boolean {
        try {
            context.startActivity(intent)
            return true
        } catch (e: Exception) {
            Log.w(TAG, "startActivity blocked (${e.message}); trying PendingIntent", e)
        }
        return try {
            val pi = PendingIntent.getActivity(
                context, intent.hashCode(), intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            pi.send()
            true
        } catch (e: Exception) {
            Log.e(TAG, "PendingIntent launch failed", e)
            false
        }
    }

    fun triggerCircleToSearch(context: Context): String {
        if (CircleToSearchTrigger.trigger(context)) return "Circle to Search via integrated trigger"
        val mictsIntent = context.packageManager
            .getLaunchIntentForPackage(CircleToSearchTrigger.MICTS_PACKAGE)
        if (mictsIntent != null) {
            mictsIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (launchIntent(context, mictsIntent)) return "Circle to Search via MiCTS"
        }
        return "Circle to Search FAILED — set Google as default assistant"
    }
}
