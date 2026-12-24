package com.example.power_remapper_app_new

import org.json.JSONArray
import org.json.JSONObject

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

    val ALL = setOf(POWER, VOLUME_UP, VOLUME_DOWN)

    fun fromKeyCode(keyCode: Int): String? = when (keyCode) {
        android.view.KeyEvent.KEYCODE_POWER -> POWER
        android.view.KeyEvent.KEYCODE_VOLUME_UP -> VOLUME_UP
        android.view.KeyEvent.KEYCODE_VOLUME_DOWN -> VOLUME_DOWN
        else -> null
    }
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
                if (key in TriggerKeys.ALL) keys.add(key)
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
