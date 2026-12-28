package com.example.keyshift_tv

import android.content.Context
import android.view.KeyEvent
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Trigger types for a remote button mapping. */
object TvTriggers {
    const val PRESS = "press"
    const val DOUBLE_PRESS = "double_press"
    const val LONG_PRESS = "long_press"
    const val NONE = "none" // passthrough / default button behavior
}

/** A single remote-button -> action mapping. */
data class TvMapping(
    val id: String,
    val keyCode: Int,
    val keyLabel: String,
    val trigger: String = TvTriggers.PRESS,
    val action: String,
    val param: String? = null,
    val paramLabel: String? = null,
    val enabled: Boolean = true,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("keyCode", keyCode)
        put("keyLabel", keyLabel)
        put("trigger", trigger)
        put("action", action)
        if (!param.isNullOrEmpty()) put("param", param)
        if (!paramLabel.isNullOrEmpty()) put("paramLabel", paramLabel)
        put("enabled", enabled)
    }

    companion object {
        fun fromJson(obj: JSONObject?): TvMapping? {
            if (obj == null) return null
            val id = obj.optString("id")
            val action = obj.optString("action")
            if (id.isEmpty() || action.isEmpty() || !obj.has("keyCode")) return null
            val keyCode = obj.optInt("keyCode", -1)
            if (keyCode < 0) return null
            val trigger = obj.optString("trigger").ifEmpty { TvTriggers.PRESS }
            return TvMapping(
                id = id,
                keyCode = keyCode,
                keyLabel = obj.optString("keyLabel").ifEmpty { TvRemoteKeyLabels.friendly(keyCode) },
                trigger = when (trigger) {
                    TvTriggers.DOUBLE_PRESS -> TvTriggers.DOUBLE_PRESS
                    TvTriggers.LONG_PRESS -> TvTriggers.LONG_PRESS
                    else -> TvTriggers.PRESS
                },
                action = action,
                param = obj.optString("param").ifEmpty { null },
                paramLabel = obj.optString("paramLabel").ifEmpty { null },
                enabled = obj.optBoolean("enabled", true),
            )
        }
    }
}

/** Friendly names for Android key codes used by TV remotes. */
object TvRemoteKeyLabels {
    fun friendly(keyCode: Int): String = when (keyCode) {
        KeyEvent.KEYCODE_DPAD_UP -> "D-pad Up"
        KeyEvent.KEYCODE_DPAD_DOWN -> "D-pad Down"
        KeyEvent.KEYCODE_DPAD_LEFT -> "D-pad Left"
        KeyEvent.KEYCODE_DPAD_RIGHT -> "D-pad Right"
        KeyEvent.KEYCODE_DPAD_CENTER -> "OK / Select"
        KeyEvent.KEYCODE_BACK -> "Back"
        KeyEvent.KEYCODE_HOME -> "Home"
        KeyEvent.KEYCODE_MENU -> "Menu"
        KeyEvent.KEYCODE_SEARCH -> "Search"
        KeyEvent.KEYCODE_INFO -> "Info"
        KeyEvent.KEYCODE_GUIDE -> "Guide"
        KeyEvent.KEYCODE_TV_INPUT -> "TV Input"
        KeyEvent.KEYCODE_SETTINGS -> "Settings"
        KeyEvent.KEYCODE_VOLUME_UP -> "Volume Up"
        KeyEvent.KEYCODE_VOLUME_DOWN -> "Volume Down"
        KeyEvent.KEYCODE_VOLUME_MUTE -> "Mute"
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> "Play / Pause"
        KeyEvent.KEYCODE_MEDIA_PLAY -> "Play"
        KeyEvent.KEYCODE_MEDIA_PAUSE -> "Pause"
        KeyEvent.KEYCODE_MEDIA_STOP -> "Stop"
        KeyEvent.KEYCODE_MEDIA_NEXT -> "Next"
        KeyEvent.KEYCODE_MEDIA_PREVIOUS -> "Previous"
        KeyEvent.KEYCODE_MEDIA_REWIND -> "Rewind"
        KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> "Fast Forward"
        KeyEvent.KEYCODE_CHANNEL_UP -> "Channel Up"
        KeyEvent.KEYCODE_CHANNEL_DOWN -> "Channel Down"
        KeyEvent.KEYCODE_POWER -> "Power"
        else -> KeyEvent.keyCodeToString(keyCode)
            .removePrefix("KEYCODE_")
            .replace('_', ' ')
    }
}

/** Persistent store for remote mappings and global pause state. */
object TvMappingStore {
    const val PREFS = "keyshift_tv_prefs"
    private const val KEY_MAPPINGS = "mappings_json"
    private const val KEY_PAUSED = "listening_paused"

    @Volatile
    private var cached: List<TvMapping>? = null

    /**
     * Safe starter examples: only rarely used remote buttons are mapped, so
     * Back, Home, D-pad, Volume and playback keys keep their normal behaviour.
     */
    private fun defaults(): List<TvMapping> = listOf(
        TvMapping(
            id = "default_menu_settings",
            keyCode = KeyEvent.KEYCODE_MENU,
            keyLabel = "Menu",
            trigger = TvTriggers.PRESS,
            action = "open_settings",
        ),
        TvMapping(
            id = "default_guide_home",
            keyCode = KeyEvent.KEYCODE_GUIDE,
            keyLabel = "Guide",
            trigger = TvTriggers.PRESS,
            action = "go_home",
        ),
    )

    fun getMappings(context: Context): List<TvMapping> {
        cached?.let { return it }
        return load(context)
    }

    private fun load(context: Context): List<TvMapping> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_MAPPINGS)) {
            val initial = defaults()
            saveMappings(context, initial)
            return initial
        }
        val raw = prefs.getString(KEY_MAPPINGS, null) ?: "{}"
        val list = try {
            val arr = JSONObject(raw).optJSONArray("mappings")
            val result = mutableListOf<TvMapping>()
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    TvMapping.fromJson(arr.optJSONObject(i))?.let { result.add(it) }
                }
            }
            result
        } catch (_: Exception) {
            emptyList()
        }
        cached = list
        return list
    }

    fun saveMappings(context: Context, mappings: List<TvMapping>): List<TvMapping> =
        saveMappingsFromJson(context, toJson(mappings).toString())

    fun toJson(mappings: List<TvMapping>): JSONObject = JSONObject().apply {
        put("mappings", JSONArray(mappings.map { it.toJson() }))
    }

    fun saveMappingsFromJson(context: Context, raw: String): List<TvMapping> {
        val parsed = mutableListOf<TvMapping>()
        try {
            val arr = JSONObject(raw).optJSONArray("mappings")
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    TvMapping.fromJson(arr.optJSONObject(i))?.let { parsed.add(it) }
                }
            }
        } catch (e: Exception) {
            throw IllegalArgumentException("Invalid mappings JSON: ${e.message}")
        }
        val json = toJson(parsed).toString()
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_MAPPINGS, json)
            .commit()
        cached = parsed
        return parsed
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
}

/** In-process state shared between the accessibility service and the UI. */
object TvRuntimeState {
    @Volatile var serviceConnected: Boolean = false
    @Volatile var lastKeyCode: Int = -1
    @Volatile var lastKeyName: String = ""
    @Volatile var lastKeyTime: String = ""
    @Volatile var lastActionStatus: String = ""
    @Volatile var lastActionTime: String = ""
    @Volatile var triggerCount: Int = 0
    @Volatile var recentKeys: String = ""

    private val recentKeyLog = ArrayDeque<String>()

    private fun now(): String =
        SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())

    @Synchronized
    fun recordKey(keyCode: Int, label: String) {
        lastKeyCode = keyCode
        lastKeyName = label
        lastKeyTime = now()
        recentKeyLog.addLast("${now()} $label ($keyCode)")
        while (recentKeyLog.size > 8) recentKeyLog.removeFirst()
        recentKeys = recentKeyLog.joinToString("\n")
    }

    @Synchronized
    fun recordAction(mapping: TvMapping, result: String) {
        triggerCount += 1
        val trigger = when (mapping.trigger) {
            TvTriggers.LONG_PRESS -> "long press"
            TvTriggers.DOUBLE_PRESS -> "double press"
            else -> "press"
        }
        lastActionStatus = "${mapping.keyLabel} ($trigger) → $result"
        lastActionTime = now()
    }
}

/**
 * While true, the accessibility service consumes the next remote key press
 * and reports it to the UI instead of running a mapping. Used by
 * "Capture remote button".
 */
object TvKeyCaptureState {
    @Volatile var active: Boolean = false
}

/** One-shot bridge from the accessibility service to MainActivity/Flutter. */
object TvKeyEvents {
    @Volatile var listener: ((Map<String, Any>) -> Unit)? = null
}

/**
 * True while the KeyShift TV activity is resumed. Mapped keys are passed
 * through untouched inside our own UI so D-pad / Back / OK always work.
 */
object KeyShiftTvAppState {
    @Volatile var uiVisible: Boolean = false
}
