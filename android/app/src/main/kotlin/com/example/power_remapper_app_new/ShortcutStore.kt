package com.example.power_remapper_app_new

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Gesture modes shown in the record screen. */
object ShortcutModes {
    const val SINGLE_PRESS = "single_press"
    const val SINGLE_LONG = "single_long"
    const val SHORT_TOGETHER = "short_together"
    const val LONG_TOGETHER = "long_together"
    const val IN_SEQUENCE = "in_sequence"
}

/** Action identifiers selectable in the record screen. */
object ShortcutActions {
    // Apps
    const val OPEN_APP = "open_app"
    const val LAUNCH_APP = "launch_app"
    const val LAUNCH_APP_SHORTCUT = "launch_app_shortcut"
    const val OPEN_URL = "open_url"
    const val SEND_INTENT = "send_intent"
    const val LAUNCH_VOICE_ASSISTANT = "launch_voice_assistant"
    const val LAUNCH_DEVICE_ASSISTANT = "launch_device_assistant"
    const val OPEN_CAMERA = "open_camera"
    const val OPEN_SETTINGS = "open_settings"
    // Navigation
    const val EXPAND_NOTIFICATIONS = "expand_notifications"
    const val TOGGLE_NOTIFICATIONS = "toggle_notifications"
    const val EXPAND_QUICK_SETTINGS = "expand_quick_settings"
    const val TOGGLE_QUICK_SETTINGS = "toggle_quick_settings"
    const val GO_BACK = "go_back"
    const val GO_HOME = "go_home"
    const val OPEN_RECENTS = "open_recents"
    const val GO_LAST_APP = "go_last_app"
    // Flashlight
    const val FLASHLIGHT_TOGGLE = "flashlight_toggle"
    const val FLASHLIGHT_ON = "flashlight_on"
    const val FLASHLIGHT_OFF = "flashlight_off"
    const val FLASHLIGHT_BRIGHTNESS = "flashlight_brightness"
    // Volume
    const val VOLUME_UP = "volume_up"
    const val VOLUME_DOWN = "volume_down"
    const val SHOW_VOLUME_DIALOG = "show_volume_dialog"
    const val INCREASE_STREAM = "increase_stream"
    const val DECREASE_STREAM = "decrease_stream"
    const val CYCLE_RINGER = "cycle_ringer"
    const val CHANGE_RINGER = "change_ringer"
    const val CYCLE_RINGER_NORMAL_VIBRATE = "cycle_ringer_normal_vibrate"
    const val RINGER_VIBRATE = "ringer_vibrate"
    const val RINGER_RING = "ringer_ring"
    const val RINGER_SILENT = "ringer_silent"
    const val UNMUTE_VOLUME = "unmute_volume"
    const val MUTE_VOLUME = "mute_volume"
    const val TOGGLE_MUTE = "toggle_mute"
    const val MUTE_MIC = "mute_mic"
    const val UNMUTE_MIC = "unmute_mic"
    const val TOGGLE_MUTE_MIC = "toggle_mute_mic"
    // Display
    const val SCREENSHOT = "screenshot"
    // Media
    const val PLAY_SOUND = "play_sound"
    const val MEDIA_PAUSE = "media_pause"
    const val MEDIA_PAUSE_APP = "media_pause_app"
    const val MEDIA_RESUME = "media_resume"
    const val MEDIA_RESUME_APP = "media_resume_app"
    const val MEDIA_PLAY_PAUSE = "media_play_pause"
    const val MEDIA_PLAY_PAUSE_APP = "media_play_pause_app"
    const val MEDIA_NEXT = "media_next"
    const val MEDIA_NEXT_APP = "media_next_app"
    const val MEDIA_PREVIOUS = "media_previous"
    const val MEDIA_PREVIOUS_APP = "media_previous_app"
    const val MEDIA_FAST_FORWARD = "media_fast_forward"
    const val MEDIA_FAST_FORWARD_APP = "media_fast_forward_app"
    const val MEDIA_REWIND = "media_rewind"
    const val MEDIA_REWIND_APP = "media_rewind_app"
    const val MEDIA_STOP = "media_stop"
    const val MEDIA_STOP_APP = "media_stop_app"
    const val MEDIA_STEP_FORWARD = "media_step_forward"
    const val MEDIA_STEP_FORWARD_APP = "media_step_forward_app"
    const val MEDIA_STEP_BACKWARD = "media_step_backward"
    const val MEDIA_STEP_BACKWARD_APP = "media_step_backward_app"
    // Interface
    const val LOCK_DEVICE = "lock_device"
    const val SLEEP_WAKE = "sleep_wake"
    const val SECURE_LOCK = "secure_lock"
    // Keyboard
    const val CUT = "cut"
    const val COPY = "copy"
    const val PASTE = "paste"
    const val MOVE_CURSOR = "move_cursor"
    const val SELECT_WORD = "select_word"
    const val SELECT_ALL = "select_all"
    const val TOGGLE_KEYBOARD = "toggle_keyboard"
    const val SHOW_KEYBOARD = "show_keyboard"
    const val HIDE_KEYBOARD = "hide_keyboard"
    const val KEYBOARD_ENTER = "keyboard_enter"
    const val SWITCH_KEYBOARD = "switch_keyboard"
    const val CYCLE_KEYBOARD_LANGUAGE = "cycle_keyboard_language"
    const val CYCLE_KEYBOARDS = "cycle_keyboards"
    // Phone
    const val START_CALL = "start_call"
    const val COMPOSE_SMS = "compose_sms"
    // Notifications
    const val SHOW_MESSAGE = "show_message"
    const val VIBRATE = "vibrate"
    // Special & variables
    const val DO_NOTHING = "do_nothing"
    const val SET_VARIABLE = "set_variable"
    const val MODIFY_VARIABLE = "modify_variable"
    const val CIRCLE_TO_SEARCH = "circle_to_search"
}

data class ShortcutConfig(
    val id: String,
    val name: String,
    val mode: String,
    val keys: List<String>,
    val action: String,
    val packageName: String? = null,
    val enabled: Boolean = true,
    val param: String? = null,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("name", name)
        put("mode", mode)
        put("keys", JSONArray(keys))
        put("action", action)
        if (!packageName.isNullOrEmpty()) put("packageName", packageName)
        put("enabled", enabled)
        if (!param.isNullOrEmpty()) put("param", param)
    }

    companion object {
        fun fromJson(obj: JSONObject): ShortcutConfig? {
            val id = obj.optString("id")
            val mode = obj.optString("mode")
            val action = obj.optString("action")
            val keys = mutableListOf<String>()
            val arr = obj.optJSONArray("keys")
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    val k = arr.optString(i)
                    if (TriggerKeys.isSupported(k)) keys.add(k)
                }
            }
            if (id.isEmpty() || mode.isEmpty() || action.isEmpty() || keys.isEmpty()) {
                return null
            }
            return ShortcutConfig(
                id = id,
                name = obj.optString("name").ifEmpty { mode },
                mode = mode,
                keys = keys,
                action = action,
                packageName = obj.optString("packageName").ifEmpty { null },
                enabled = obj.optBoolean("enabled", true),
                param = obj.optString("param").ifEmpty { null },
            )
        }
    }
}

/**
 * Persistent store for the full list of shortcuts, global pause state and
 * ringer-cycle state. Shared by the accessibility service, assistant path
 * and Flutter UI.
 */
object ShortcutStore {
    const val PREFS = "power_remapper_prefs"
    private const val KEY_SHORTCUTS = "shortcuts_json"
    private const val KEY_PAUSED = "shortcuts_paused"
    private const val KEY_RINGER_INDEX = "ringer_cycle_index"
    private const val KEY_RINGER_INDEX_2 = "ringer_cycle_2_index"
    const val EMPTY_JSON = "{\"shortcuts\":[]}"

    @Volatile
    private var cached: List<ShortcutConfig>? = null

    fun getShortcuts(context: Context): List<ShortcutConfig> {
        cached?.let { return it }
        return load(context)
    }

    private fun defaults(): List<ShortcutConfig> = listOf(
        ShortcutConfig(
            id = "default_long_power",
            name = "Long Power",
            mode = ShortcutModes.SINGLE_LONG,
            keys = listOf(TriggerKeys.POWER),
            action = ShortcutActions.OPEN_APP,
        ),
        ShortcutConfig(
            id = "default_short_volup_power",
            name = "Short Vol Up + Power",
            mode = ShortcutModes.SHORT_TOGETHER,
            keys = listOf(TriggerKeys.VOLUME_UP, TriggerKeys.POWER),
            action = ShortcutActions.SCREENSHOT,
        ),
        ShortcutConfig(
            id = "default_long_volup_voldown",
            name = "Long Vol Up + Down",
            mode = ShortcutModes.LONG_TOGETHER,
            keys = listOf(TriggerKeys.VOLUME_UP, TriggerKeys.VOLUME_DOWN),
            action = ShortcutActions.CYCLE_RINGER,
        ),
    )

    private fun load(context: Context): List<ShortcutConfig> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_SHORTCUTS)) {
            // First launch: seed the three example shortcuts from the design.
            val initial = defaults()
            saveShortcuts(context, initial)
            return initial
        }
        val json = prefs.getString(KEY_SHORTCUTS, EMPTY_JSON) ?: EMPTY_JSON
        val list = try {
            val arr = JSONObject(json).optJSONArray("shortcuts")
            val result = mutableListOf<ShortcutConfig>()
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { ShortcutConfig.fromJson(it) }
                        ?.let { result.add(it) }
                }
            }
            result
        } catch (e: Exception) {
            emptyList()
        }
        cached = list
        return list
    }

    fun saveShortcuts(context: Context, shortcuts: List<ShortcutConfig>): String {
        val json = JSONObject().apply {
            put("shortcuts", JSONArray(shortcuts.map { it.toJson() }))
        }.toString()
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_SHORTCUTS, json)
            .commit()
        cached = shortcuts
        return json
    }

    fun isPaused(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_PAUSED, false)

    fun setPaused(context: Context, paused: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_PAUSED, paused)
            .commit()
    }

    /**
     * Persisted ringer-cycle position so OEMs that report a stale
     * [AudioManager.getRingerMode] cannot trap the cycle on one mode.
     * [count] is 3 for Normal/Vibrate/Silent or 2 for Normal/Vibrate.
     */
    fun nextRingerIndex(context: Context, count: Int = 3): Int {
        val steps = count.coerceIn(2, 3)
        val key = if (steps == 2) KEY_RINGER_INDEX_2 else KEY_RINGER_INDEX
        return nextIndexFor(context, key, steps) // 0 = Ring, 1 = Vibrate, 2 = Silent
    }

    /**
     * Persisted cycle position under an arbitrary [key] (e.g. one per
     * user-selected set of ringer modes for Change ringer mode).
     */
    fun nextIndexFor(context: Context, key: String, count: Int): Int {
        if (count <= 0) return 0
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val next = (prefs.getInt(key, -1) + 1) % count
        prefs.edit().putInt(key, next).apply()
        return next
    }
}
