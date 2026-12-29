package com.example.power_remapper_app_new

import org.json.JSONArray
import org.json.JSONObject
import android.view.KeyEvent
import java.util.Locale

/**
 * A user-recorded hardware trigger: an ordered list of steps.
 * Each step holds a set of keys simultaneously for [holdMs] milliseconds.
 *
 * Examples:
 *  - Power + Volume Up held together:
 *      steps = [TriggerStep(["POWER", "VOLUME_UP"], 600)]
 *  - Volume Up + Volume Down held together:
 *      steps = [TriggerStep(["VOLUME_UP", "VOLUME_DOWN"], 600)]
 *  - Power tap, then Volume Up tap (sequential):
 *      steps = [TriggerStep(["POWER"], 120), TriggerStep(["VOLUME_UP"], 120)]
 *
 * Key names match Flutter's recorder exactly.
 */
object TriggerKeys {
    const val POWER = "POWER"
    const val VOLUME_UP = "VOLUME_UP"
    const val VOLUME_DOWN = "VOLUME_DOWN"

    // Buttons emitted by connected input devices (gamepads, keyboards,
    // mice, TV remotes). They surface as KeyEvents with these keycodes.
    const val BUTTON_A = "BUTTON_A"
    const val BUTTON_B = "BUTTON_B"
    const val BUTTON_X = "BUTTON_X"
    const val BUTTON_Y = "BUTTON_Y"
    const val DPAD_UP = "DPAD_UP"
    const val DPAD_DOWN = "DPAD_DOWN"
    const val DPAD_LEFT = "DPAD_LEFT"
    const val DPAD_RIGHT = "DPAD_RIGHT"
    const val BACK = "BACK"
    const val HOME = "HOME"
    const val MENU = "MENU"
    const val SEARCH = "SEARCH"
    const val MEDIA_PLAY = "MEDIA_PLAY"
    const val MEDIA_PLAY_PAUSE = "MEDIA_PLAY_PAUSE"
    const val MEDIA_PAUSE = "MEDIA_PAUSE"
    const val MEDIA_STOP = "MEDIA_STOP"
    const val MEDIA_NEXT = "MEDIA_NEXT"
    const val MEDIA_PREVIOUS = "MEDIA_PREVIOUS"
    const val MEDIA_FAST_FORWARD = "MEDIA_FAST_FORWARD"
    const val MEDIA_REWIND = "MEDIA_REWIND"

    val ALL = setOf(
        POWER, VOLUME_UP, VOLUME_DOWN,
        BUTTON_A, BUTTON_B, BUTTON_X, BUTTON_Y,
        DPAD_UP, DPAD_DOWN, DPAD_LEFT, DPAD_RIGHT,
        BACK, HOME, MENU, SEARCH,
        MEDIA_PLAY, MEDIA_PLAY_PAUSE, MEDIA_PAUSE, MEDIA_STOP,
        MEDIA_NEXT, MEDIA_PREVIOUS, MEDIA_FAST_FORWARD, MEDIA_REWIND,
    )

    fun fromKeyCode(keyCode: Int): String? = when (keyCode) {
        android.view.KeyEvent.KEYCODE_POWER -> POWER
        android.view.KeyEvent.KEYCODE_VOLUME_UP -> VOLUME_UP
        android.view.KeyEvent.KEYCODE_VOLUME_DOWN -> VOLUME_DOWN
        android.view.KeyEvent.KEYCODE_BUTTON_A -> BUTTON_A
        android.view.KeyEvent.KEYCODE_BUTTON_B -> BUTTON_B
        android.view.KeyEvent.KEYCODE_BUTTON_X -> BUTTON_X
        android.view.KeyEvent.KEYCODE_BUTTON_Y -> BUTTON_Y
        android.view.KeyEvent.KEYCODE_DPAD_UP -> DPAD_UP
        android.view.KeyEvent.KEYCODE_DPAD_DOWN -> DPAD_DOWN
        android.view.KeyEvent.KEYCODE_DPAD_LEFT -> DPAD_LEFT
        android.view.KeyEvent.KEYCODE_DPAD_RIGHT -> DPAD_RIGHT
        android.view.KeyEvent.KEYCODE_BACK -> BACK
        android.view.KeyEvent.KEYCODE_HOME -> HOME
        android.view.KeyEvent.KEYCODE_MENU -> MENU
        android.view.KeyEvent.KEYCODE_SEARCH -> SEARCH
        android.view.KeyEvent.KEYCODE_MEDIA_PLAY -> MEDIA_PLAY
        android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> MEDIA_PLAY_PAUSE
        android.view.KeyEvent.KEYCODE_MEDIA_PAUSE -> MEDIA_PAUSE
        android.view.KeyEvent.KEYCODE_MEDIA_STOP -> MEDIA_STOP
        android.view.KeyEvent.KEYCODE_MEDIA_NEXT -> MEDIA_NEXT
        android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS -> MEDIA_PREVIOUS
        android.view.KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> MEDIA_FAST_FORWARD
        android.view.KeyEvent.KEYCODE_MEDIA_REWIND -> MEDIA_REWIND
        else -> null
    }

    /**
     * Key name for any button emitted by a connected input device that does
     * not have a fixed friendly name, e.g. KEY_BUTTON_1, KEY_A, KEY_3.
     * Only buttons actually pressed while recording are shown in the editor.
     */
    fun dynamicKey(keyCode: Int): String =
        "KEY_" + KeyEvent.keyCodeToString(keyCode)
            .removePrefix("KEYCODE_")
            .uppercase(Locale.ROOT)

    /** Both the fixed named keys and dynamically recorded device buttons. */
    fun isSupported(key: String): Boolean = key in ALL || key.startsWith("KEY_")
}

data class TriggerStep(
    val keys: Set<String>,
    val holdMs: Long,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("keys", JSONArray(keys.sorted()))
        put("holdMs", holdMs)
    }

    companion object {
        fun fromJson(obj: JSONObject): TriggerStep? {
            val arr = obj.optJSONArray("keys") ?: return null
            val keys = mutableSetOf<String>()
            for (i in 0 until arr.length()) {
                val key = arr.optString(i)
                if (TriggerKeys.isSupported(key)) keys.add(key)
            }
            if (keys.isEmpty()) return null
            val holdMs = (obj.optLong("holdMs", 400L)).coerceIn(0L, 10_000L)
            return TriggerStep(keys, holdMs)
        }
    }
}

data class TriggerSequence(
    val steps: List<TriggerStep>,
) {
    fun isEmpty(): Boolean = steps.isEmpty()

    fun toJson(): String = JSONObject().apply {
        put("steps", JSONArray(steps.map { it.toJson() }))
    }.toString()

    companion object {
        const val EMPTY_JSON = "{\"steps\":[]}"

        fun fromJson(json: String?): TriggerSequence {
            if (json.isNullOrBlank()) return TriggerSequence(emptyList())
            return try {
                val arr = JSONObject(json).optJSONArray("steps") ?: return TriggerSequence(emptyList())
                val steps = mutableListOf<TriggerStep>()
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { TriggerStep.fromJson(it) }?.let { steps.add(it) }
                }
                TriggerSequence(steps)
            } catch (e: Exception) {
                TriggerSequence(emptyList())
            }
        }
    }
}

/** In-process event bus for streaming hardware key events to the Flutter recorder. */
object HardwareKeyBus {
    @Volatile
    var listener: ((String) -> Unit)? = null

    fun emit(event: String) {
        listener?.invoke(event)
    }
}
