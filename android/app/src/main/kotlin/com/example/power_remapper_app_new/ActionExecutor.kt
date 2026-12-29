package com.example.power_remapper_app_new

import android.annotation.SuppressLint
import android.app.Activity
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
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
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
    private const val KEY_SILENT_RING_VOL = "silent_ring_vol"
    private const val KEY_SILENT_NOTIF_VOL = "silent_notif_vol"

    /**
     * Hidden `AudioManager.FLAG_FROM_KEY` (1 << 12): marks a volume
     * adjustment as coming from a hardware volume key. AudioService exempts
     * such adjustments from the Do Not Disturb policy-access check in
     * `checkForRingerModeChange`, which is how the physical volume keys can
     * enter/leave Silent without Notification policy access.
     */
    private const val FLAG_FROM_KEY = 1 shl 12

    const val KEY_VIBRATE_ON_TRIGGER = "vibrate_on_trigger"

    @Volatile
    var accessibilityService: PowerButtonAccessibilityService? = null

    /**
     * The phone's visible activity, if any. Ringer actions triggered from the
     * accessibility service reuse it so the Android 17 background audio
     * hardening is satisfied without launching a second activity (which
     * causes a visible screen flash).
     */
    @Volatile
    var currentActivity: Activity? = null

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
            // Same OS default assistant as LAUNCH_VOICE_ASSISTANT; kept as an
            // alias for shortcuts saved before the duplicate was removed.
            ShortcutActions.LAUNCH_DEVICE_ASSISTANT ->
                runAction(context, s.copy(action = ShortcutActions.LAUNCH_VOICE_ASSISTANT))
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
            ShortcutActions.TOGGLE_NOTIFICATIONS -> toggleShade(
                AccessibilityServiceConst.GLOBAL_ACTION_NOTIFICATIONS, "notifications"
            )
            ShortcutActions.EXPAND_QUICK_SETTINGS -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_QUICK_SETTINGS, "Expanded quick settings"
            )
            ShortcutActions.TOGGLE_QUICK_SETTINGS -> toggleShade(
                AccessibilityServiceConst.GLOBAL_ACTION_QUICK_SETTINGS, "quick settings"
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
            ShortcutActions.CYCLE_RINGER,
            ShortcutActions.CYCLE_RINGER_NORMAL_VIBRATE,
            ShortcutActions.CHANGE_RINGER,
            ShortcutActions.RINGER_VIBRATE,
            ShortcutActions.RINGER_RING,
            ShortcutActions.RINGER_SILENT -> runRingerAction(context, s)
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
            // The _app and step_* variants were removed from the picker; keep
            // them as aliases so shortcuts saved earlier still work.
            ShortcutActions.MEDIA_PAUSE, ShortcutActions.MEDIA_PAUSE_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_PAUSE, null)
            ShortcutActions.MEDIA_RESUME, ShortcutActions.MEDIA_RESUME_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY, null)
            ShortcutActions.MEDIA_PLAY_PAUSE, ShortcutActions.MEDIA_PLAY_PAUSE_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, null)
            ShortcutActions.MEDIA_NEXT, ShortcutActions.MEDIA_NEXT_APP,
            ShortcutActions.MEDIA_STEP_FORWARD, ShortcutActions.MEDIA_STEP_FORWARD_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT, null)
            ShortcutActions.MEDIA_PREVIOUS, ShortcutActions.MEDIA_PREVIOUS_APP,
            ShortcutActions.MEDIA_STEP_BACKWARD, ShortcutActions.MEDIA_STEP_BACKWARD_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, null)
            ShortcutActions.MEDIA_FAST_FORWARD, ShortcutActions.MEDIA_FAST_FORWARD_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, null)
            ShortcutActions.MEDIA_REWIND, ShortcutActions.MEDIA_REWIND_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_REWIND, null)
            ShortcutActions.MEDIA_STOP, ShortcutActions.MEDIA_STOP_APP ->
                mediaKey(context, KeyEvent.KEYCODE_MEDIA_STOP, null)

            // ── Interface ─────────────────────────────────────────────
            ShortcutActions.LOCK_DEVICE, ShortcutActions.SECURE_LOCK -> globalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_LOCK_SCREEN, "Device locked"
            )
            ShortcutActions.SLEEP_WAKE -> {
                val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                if (pm?.isInteractive == true) {
                    globalAction(AccessibilityServiceConst.GLOBAL_ACTION_LOCK_SCREEN, "Device locked")
                } else {
                    wakeScreen(context)
                    "Device woke"
                }
            }

            // ── Keyboard ─────────────────────────────────────────────
            ShortcutActions.CUT -> textNodeAction(AccessibilityNodeInfo.ACTION_CUT, KeyEvent.KEYCODE_X, "Cut")
            ShortcutActions.COPY -> textNodeAction(AccessibilityNodeInfo.ACTION_COPY, KeyEvent.KEYCODE_C, "Copy")
            ShortcutActions.PASTE -> textNodeAction(AccessibilityNodeInfo.ACTION_PASTE, KeyEvent.KEYCODE_V, "Paste")
            ShortcutActions.SELECT_ALL -> selectAllAction("Select all")
            ShortcutActions.SELECT_WORD -> selectWordAction("Select word")
            ShortcutActions.MOVE_CURSOR -> movementAction(
                forward = true,
                granularity = AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER,
                fallbackKey = KeyEvent.KEYCODE_DPAD_RIGHT,
                label = "Moved cursor",
            )
            ShortcutActions.KEYBOARD_ENTER -> imeEnterAction("Enter/send")
            ShortcutActions.TOGGLE_KEYBOARD -> keyboardControl(context, KeyboardControlActivity.MODE_TOGGLE)
            ShortcutActions.SHOW_KEYBOARD -> keyboardControl(context, KeyboardControlActivity.MODE_SHOW)
            ShortcutActions.HIDE_KEYBOARD -> keyboardControl(context, KeyboardControlActivity.MODE_HIDE)
            ShortcutActions.SWITCH_KEYBOARD -> keyboardControl(context, KeyboardControlActivity.MODE_SWITCH)
            ShortcutActions.CYCLE_KEYBOARD_LANGUAGE -> keyboardControl(context, KeyboardControlActivity.MODE_CYCLE_LANGUAGE)
            ShortcutActions.CYCLE_KEYBOARDS -> keyboardControl(context, KeyboardControlActivity.MODE_CYCLE_KEYBOARDS)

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
        const val GLOBAL_ACTION_DPAD_RIGHT = 19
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

    /**
     * Ringer/volume APIs are silently ignored on Android 17+ when called from
     * a background service. When triggered from the accessibility service,
     * hop through a transparent foreground activity first.
     */
    private fun runRingerAction(context: Context, s: ShortcutConfig): String {
        val act = (context as? Activity) ?: ActionExecutor.currentActivity
        if (act != null) {
            return applyRingerAction(act, s.action, s.param)
        }
        val intent = Intent(context, RingerControlActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
            putExtra(RingerControlActivity.EXTRA_ACTION, s.action)
            putExtra(RingerControlActivity.EXTRA_PARAM, s.param)
        }
        return if (launchIntent(context, intent)) {
            "Applying ringer action…"
        } else {
            "FAILED to apply ringer action"
        }
    }

    /** Called by [RingerControlActivity] while visible, and by foreground tests. */
    fun applyRingerAction(context: Context, action: String, param: String?): String = when (action) {
        ShortcutActions.CYCLE_RINGER -> cycleRinger(context, 3)
        ShortcutActions.CYCLE_RINGER_NORMAL_VIBRATE -> cycleRinger(context, 2)
        ShortcutActions.RINGER_VIBRATE -> setRingerMode(context, AudioManager.RINGER_MODE_VIBRATE, "Vibrate")
        ShortcutActions.RINGER_RING -> setRingerMode(context, AudioManager.RINGER_MODE_NORMAL, "Ring")
        ShortcutActions.RINGER_SILENT -> setRingerMode(context, AudioManager.RINGER_MODE_SILENT, "Silent")
        ShortcutActions.CHANGE_RINGER -> changeRinger(context, param)
        else -> "Unknown ringer action: $action"
    }

    /**
     * Change ringer mode for one selected mode, or cycles through the
     * selected modes when several are chosen. [param] is a comma-separated
     * list (e.g. "silent" or "ring,vibrate,silent"); a single legacy value
     * such as "vibrate" keeps setting that mode directly.
     */
    private fun changeRinger(context: Context, param: String?): String {
        if (param.isNullOrBlank()) {
            return "No ringer mode selected (ring / vibrate / silent)"
        }
        val modes = mutableListOf<Pair<Int, String>>()
        for (raw in param.lowercase().split(',', '+', ';')) {
            val token = raw.trim()
            if (token.isEmpty()) continue
            val pair = when (token) {
                "ring", "normal" -> AudioManager.RINGER_MODE_NORMAL to "Ring"
                "vibrate" -> AudioManager.RINGER_MODE_VIBRATE to "Vibrate"
                "silent", "mute" -> AudioManager.RINGER_MODE_SILENT to "Silent"
                else -> return "Unknown ringer mode: $token (use ring / vibrate / silent)"
            }
            if (pair !in modes) modes.add(pair)
        }
        if (modes.isEmpty()) {
            return "No ringer mode selected (ring / vibrate / silent)"
        }
        if (modes.size == 1) {
            val (mode, label) = modes.first()
            return setRingerMode(context, mode, label)
        }
        // Multiple modes: cycle in the stored order with a per-selection
        // persisted index (same stale-mode guard as cycleRinger).
        val key = "change_ringer_index_" +
            modes.joinToString("_") { it.second.lowercase() }
        val (mode, label) = modes[ShortcutStore.nextIndexFor(context, key, modes.size)]
        return setRingerMode(context, mode, "$label (cycled)")
    }

    /**
     * Applies a ringer mode, verifying the result by reading the mode back.
     *
     * Silent is special on Android N+: entering or leaving
     * [AudioManager.RINGER_MODE_SILENT] would toggle Do Not Disturb, so
     * `setRingerMode(SILENT)` throws a SecurityException unless the app has
     * Notification policy (DND) access — which Vivo/OriginOS does not even
     * list for sideloaded apps. We therefore:
     *   1. try the direct `setRingerMode` call (works with policy access,
     *      and never uses total-silence DND),
     *   2. fall back to the hardware volume-key path
     *      (`FLAG_ALLOW_RINGER_MODES|FLAG_FROM_KEY` volume-down from
     *      Vibrate), which AudioService exempts from the policy check —
     *      this is the same path the physical volume keys use,
     *   3. only then fall back to muting the ring/notification streams
     *      (mode stays Vibrate, so it is reported honestly as muted).
     */
    private fun setRingerMode(context: Context, mode: Int, label: String): String {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return "Audio service unavailable"
        val nm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        } else null
        val policyGranted = nm?.isNotificationPolicyAccessGranted == true
        val zen = runCatching {
            Settings.Global.getInt(context.contentResolver, "zen_mode", 0)
        }.getOrDefault(-1)
        Log.i(
            TAG,
            "setRingerMode target=${modeName(mode)} before=${modeName(audio.ringerMode)} " +
                "policy=$policyGranted zen=$zen"
        )

        if (mode == AudioManager.RINGER_MODE_SILENT) {
            val entered = enterSilent(audio)
            return if (entered) {
                Log.i(TAG, "Silent entered, mode=${modeName(audio.ringerMode)}")
                "$label mode set"
            } else {
                // Last resort: streams at zero (mode itself stays Vibrate).
                muteRingAndNotificationStreams(context, audio)
                Log.w(
                    TAG,
                    "Silent not entered (mode=${modeName(audio.ringerMode)}); " +
                        "ring/notification streams muted instead"
                )
                "$label mode NOT entered (still ${modeName(audio.ringerMode)}; " +
                    "ring/notification muted)"
            }
        }

        // Ring / Vibrate. Leaving real Silent is gated the same way as
        // entering it, so exit through the volume-key path when needed.
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) {
            runCatching { audio.setRingerMode(mode) }
                .onFailure { Log.w(TAG, "Direct exit from Silent failed", it) }
            if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) {
                exitSilentViaVolumeKey(audio, mode)
            }
        } else {
            runCatching { audio.setRingerMode(mode) }
                .onFailure { Log.w(TAG, "setRingerMode($label) failed", it) }
        }
        // Restore volumes that a previous muted fallback zeroed.
        restoreRingAndNotificationStreams(context, audio)
        if (mode == AudioManager.RINGER_MODE_NORMAL) {
            runCatching {
                audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_UNMUTE, 0)
            }
        }
        val applied = audio.ringerMode == mode
        Log.i(TAG, "setRingerMode $label applied=$applied now=${modeName(audio.ringerMode)}")
        return if (applied) "$label mode set" else "FAILED to set $label mode " +
            "(now ${modeName(audio.ringerMode)})"
    }

    private fun modeName(mode: Int): String = when (mode) {
        AudioManager.RINGER_MODE_NORMAL -> "NORMAL"
        AudioManager.RINGER_MODE_VIBRATE -> "VIBRATE"
        AudioManager.RINGER_MODE_SILENT -> "SILENT"
        else -> "UNKNOWN($mode)"
    }

    /** Enters Silent without needing Notification policy access. */
    private fun enterSilent(audio: AudioManager): Boolean {
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) return true
        // 1. Direct call — allowed when policy access is granted.
        runCatching { audio.setRingerMode(AudioManager.RINGER_MODE_SILENT) }
            .onFailure { Log.w(TAG, "Direct setRingerMode(SILENT) failed", it) }
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) return true

        // 2. Volume-key path: from Vibrate, volume-down enters Silent when
        //    the device allows it (volumeDownToEnterSilent). FLAG_FROM_KEY
        //    exempts this from the DND policy-access check, exactly like a
        //    physical volume key press.
        if (audio.ringerMode != AudioManager.RINGER_MODE_VIBRATE) {
            runCatching { audio.setRingerMode(AudioManager.RINGER_MODE_VIBRATE) }
                .onFailure { Log.w(TAG, "setRingerMode(VIBRATE) before silent failed", it) }
        }
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) return true
        if (audio.ringerMode != AudioManager.RINGER_MODE_VIBRATE) return false
        val flags = AudioManager.FLAG_ALLOW_RINGER_MODES or FLAG_FROM_KEY
        // Reset AudioService's previous-direction tracking: the Vibrate ->
        // Silent transition only fires when the previous adjustment was not
        // already volume-down.
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_SAME, flags) }
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_LOWER, flags) }
            .onFailure { Log.w(TAG, "Volume-key enter Silent failed", it) }
        Log.i(TAG, "After volume-key silent attempt mode=${modeName(audio.ringerMode)}")
        return audio.ringerMode == AudioManager.RINGER_MODE_SILENT
    }

    /** Leaves Silent via the volume-key path; ends in [targetMode] if possible. */
    private fun exitSilentViaVolumeKey(audio: AudioManager, targetMode: Int): Boolean {
        val flags = AudioManager.FLAG_ALLOW_RINGER_MODES or FLAG_FROM_KEY
        // Unmute from Silent goes straight to Normal internally.
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_UNMUTE, flags) }
            .onFailure { Log.w(TAG, "Volume-key exit Silent (unmute) failed", it) }
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) {
            // Raise from Silent goes to Vibrate internally.
            runCatching { audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_RAISE, flags) }
                .onFailure { Log.w(TAG, "Volume-key exit Silent (raise) failed", it) }
        }
        if (audio.ringerMode != AudioManager.RINGER_MODE_SILENT &&
            audio.ringerMode != targetMode
        ) {
            // Normal <-> Vibrate transitions need no policy access.
            runCatching { audio.setRingerMode(targetMode) }
        }
        Log.i(TAG, "After volume-key exit silent attempt mode=${modeName(audio.ringerMode)}")
        return audio.ringerMode == targetMode
    }

    /** Without Notification policy access, true Silent can't be entered via
     * DND; mute the ring and notification streams as a best effort and
     * remember the previous volumes so they can be restored later. */
    private fun muteRingAndNotificationStreams(context: Context, audio: AudioManager) {
        val prefs = context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
        val ringVol = audio.getStreamVolume(AudioManager.STREAM_RING)
        val notifVol = audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION)
        prefs.edit()
            .putInt(KEY_SILENT_RING_VOL, ringVol)
            .putInt(KEY_SILENT_NOTIF_VOL, notifVol)
            .apply()
        runCatching { audio.setStreamVolume(AudioManager.STREAM_RING, 0, 0) }
        runCatching { audio.setStreamVolume(AudioManager.STREAM_NOTIFICATION, 0, 0) }
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_MUTE, 0) }
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_NOTIFICATION, AudioManager.ADJUST_MUTE, 0) }
    }

    /** Restore stream volumes that were muted for Silent (if any). */
    private fun restoreRingAndNotificationStreams(context: Context, audio: AudioManager) {
        val prefs = context.getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
        val ringVol = prefs.getInt(KEY_SILENT_RING_VOL, -1)
        val notifVol = prefs.getInt(KEY_SILENT_NOTIF_VOL, -1)
        if (ringVol < 0 && notifVol < 0) return
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_UNMUTE, 0) }
        runCatching { audio.adjustStreamVolume(AudioManager.STREAM_NOTIFICATION, AudioManager.ADJUST_UNMUTE, 0) }
        runCatching { audio.setStreamVolume(AudioManager.STREAM_RING, ringVol, 0) }
        runCatching { audio.setStreamVolume(AudioManager.STREAM_NOTIFICATION, notifVol, 0) }
        prefs.edit()
            .remove(KEY_SILENT_RING_VOL)
            .remove(KEY_SILENT_NOTIF_VOL)
            .apply()
    }

    private fun cycleRinger(context: Context, count: Int): String {
        val modes = intArrayOf(
            AudioManager.RINGER_MODE_NORMAL,
            AudioManager.RINGER_MODE_VIBRATE,
            AudioManager.RINGER_MODE_SILENT,
        ).take(count.coerceIn(2, 3))
        // Use a persisted index: OEMs often report a stale ringerMode, which
        // previously trapped the cycle on Vibrate.
        val next = modes[ShortcutStore.nextRingerIndex(context, modes.size)]
        val label = when (next) {
            AudioManager.RINGER_MODE_VIBRATE -> "Vibrate"
            AudioManager.RINGER_MODE_SILENT -> "Silent"
            else -> "Ring"
        }
        return setRingerMode(context, next, "$label (cycled)")
    }

    /** Last shade state produced by our own toggle calls — no screen reading. */
    @Volatile
    private var lastShadeOpen = false

    /** True when the notification/quick-settings shade is currently open. */
    fun isShadeExpanded(): Boolean {
        val service = accessibilityService ?: return lastShadeOpen
        if (service.shadeExpanded) return true
        val detected = runCatching {
            service.windows.orEmpty().any { window ->
                if (window.type != AccessibilityWindowInfo.TYPE_SYSTEM) return@any false
                val root = window.root ?: return@any false
                val cls = try {
                    root.className?.toString().orEmpty()
                } finally {
                    root.recycle()
                }
                cls.contains("NotificationShade", true) ||
                    cls.contains("NotificationPanel", true) ||
                    cls.contains("QuickSettings", true) ||
                    cls.contains("StatusBarWindow", true)
            }
        }.getOrDefault(false)
        return detected || lastShadeOpen
    }

    private fun toggleShade(expandAction: Int, label: String): String {
        val service = accessibilityService ?: return "FAILED: accessibility service not bound"
        return if (isShadeExpanded()) {
            val dismissed = service.performGlobalAction(
                AccessibilityServiceConst.GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE
            ) || collapseShadeByNode(service)
            if (dismissed) {
                lastShadeOpen = false
                "Closed $label"
            } else {
                "FAILED: dismiss shade refused"
            }
        } else {
            val result = globalAction(expandAction, "Expanded $label")
            if (result.startsWith("Expanded")) lastShadeOpen = true
            result
        }
    }

    /** OEM fallback: collapse the shade via an accessibility ACTION_COLLAPSE node. */
    private fun collapseShadeByNode(service: android.accessibilityservice.AccessibilityService): Boolean {
        return runCatching {
            val roots = service.windows.orEmpty()
                .filter { it.type == AccessibilityWindowInfo.TYPE_SYSTEM }
                .mapNotNull { it.root }
            roots.any { root ->
                try {
                    hasCollapseAction(root)
                } finally {
                    root.recycle()
                }
            }
        }.getOrDefault(false)
    }

    private fun hasCollapseAction(node: AccessibilityNodeInfo): Boolean {
        if (canPerform(node, AccessibilityNodeInfo.ACTION_COLLAPSE) &&
            node.performAction(AccessibilityNodeInfo.ACTION_COLLAPSE)
        ) return true
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            try {
                if (hasCollapseAction(child)) return true
            } finally {
                child.recycle()
            }
        }
        return false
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

    /** Focused editable node, or null when window content is unavailable. */
    private fun focusedNode(): AccessibilityNodeInfo? {
        val root = accessibilityService?.rootInActiveWindow ?: return null
        val focused = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
            ?: root.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY)
        root.recycle()
        return focused
    }

    private fun canPerform(node: AccessibilityNodeInfo, actionId: Int): Boolean =
        node.actionList.any { it.id == actionId }

    /** Supported accessibility action first; hidden key injection only as fallback. */
    private fun textNodeAction(action: Int, fallbackKey: Int, label: String): String {
        val node = focusedNode() ?: return ctrlKey(fallbackKey, label)
        return try {
            if (canPerform(node, action) && node.performAction(action)) label
            else ctrlKey(fallbackKey, label)
        } catch (e: Exception) {
            ctrlKey(fallbackKey, label)
        } finally {
            node.recycle()
        }
    }

    private fun selectAllAction(label: String): String {
        val node = focusedNode() ?: return ctrlKey(KeyEvent.KEYCODE_A, label)
        return try {
            val action = AccessibilityNodeInfo.ACTION_SET_SELECTION
            val args = Bundle().apply {
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, 0)
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, Int.MAX_VALUE)
            }
            if (canPerform(node, action) && node.performAction(action, args)) label
            else ctrlKey(KeyEvent.KEYCODE_A, label)
        } catch (e: Exception) {
            ctrlKey(KeyEvent.KEYCODE_A, label)
        } finally {
            node.recycle()
        }
    }

    private fun movementAction(
        forward: Boolean,
        granularity: Int,
        fallbackKey: Int,
        label: String,
    ): String {
        val node = focusedNode() ?: return injectKey(fallbackKey, 0, label)
        return try {
            val action = if (forward) {
                AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY
            } else {
                AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY
            }
            val args = Bundle().apply {
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT, granularity)
                putBoolean(AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN, false)
            }
            if (canPerform(node, action) && node.performAction(action, args)) label
            else injectKey(fallbackKey, 0, label)
        } catch (e: Exception) {
            injectKey(fallbackKey, 0, label)
        } finally {
            node.recycle()
        }
    }

    private fun selectWordAction(label: String): String {
        val node = focusedNode() ?: return selectWordKey(label)
        return try {
            val prev = AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY
            val next = AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY
            val prevArgs = Bundle().apply {
                putInt(
                    AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT,
                    AccessibilityNodeInfo.MOVEMENT_GRANULARITY_WORD,
                )
                putBoolean(AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN, false)
            }
            val nextArgs = Bundle().apply {
                putInt(
                    AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT,
                    AccessibilityNodeInfo.MOVEMENT_GRANULARITY_WORD,
                )
                putBoolean(AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN, true)
            }
            if (canPerform(node, prev) && canPerform(node, next) &&
                node.performAction(prev, prevArgs) && node.performAction(next, nextArgs)
            ) label else selectWordKey(label)
        } catch (e: Exception) {
            selectWordKey(label)
        } finally {
            node.recycle()
        }
    }

    private fun imeEnterAction(label: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val node = focusedNode()
            if (node != null) {
                return try {
                    val id = AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id
                    if (canPerform(node, id) && node.performAction(id)) label
                    else injectKey(KeyEvent.KEYCODE_ENTER, 0, label)
                } catch (e: Exception) {
                    injectKey(KeyEvent.KEYCODE_ENTER, 0, label)
                } finally {
                    node.recycle()
                }
            }
        }
        return injectKey(KeyEvent.KEYCODE_ENTER, 0, label)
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

    private fun selectWordKey(label: String): String =
        injectKey(KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.META_CTRL_ON or KeyEvent.META_SHIFT_ON, label)

    /** IME calls need an Activity window token; KeyboardControlActivity provides one. */
    private fun keyboardControl(context: Context, mode: String): String {
        val intent = Intent(context, KeyboardControlActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
            putExtra(KeyboardControlActivity.EXTRA_MODE, mode)
        }
        return if (launchIntent(context, intent)) {
            KeyboardControlActivity.resultLabel(mode)
        } else {
            "FAILED to control keyboard"
        }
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
