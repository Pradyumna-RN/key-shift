package com.example.power_remapper_app_new

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Multi-shortcut hardware gesture matcher.
 *
 * Modes (matching the Record screen):
 *  - SINGLE_PRESS     one key tapped briefly
 *  - SINGLE_LONG      one key held >= [LONG_PRESS_MS]
 *  - SHORT_TOGETHER   2+ keys pressed together briefly
 *  - LONG_TOGETHER    2+ keys held together >= [LONG_PRESS_MS]
 *  - IN_SEQUENCE      keys tapped one after another in order
 *
 * Key handling rules:
 *  - POWER is consumed when any shortcut uses it (so the system power menu /
 *    lock doesn't race the matcher). A short unmatched POWER tap locks the
 *    screen via GLOBAL_ACTION_LOCK_SCREEN, preserving normal behaviour.
 *    If the OEM never delivers POWER to accessibility services, the system
 *    long-press → Assistant → [AssistantSession] path still runs the
 *    "Long Power" shortcut.
 *  - The first press of a volume key always passes through so normal volume
 *    up/down and auto-repeat keep working; only chord partners are consumed.
 *  - Every consumed DOWN is paired with a consumed UP. A short post-fire
 *    suppression window swallows trailing repeats/UPs so the app opened by
 *    the shortcut never receives phantom presses.
 */
class PowerButtonAccessibilityService : AccessibilityService() {
    companion object {
        const val TAG = "PowerButtonAccessibilityService"
        const val DEBUG_PREFS = "power_remapper_debug"

        private const val LONG_PRESS_MS = 500L
        // Release-time fallback: a press held at least this long still counts
        // as "long" even if released a few ms before the hold timer fired.
        private const val LONG_RELEASE_MIN_MS = 400L
        private const val SHORT_MAX_MS = 480L
        private const val TOGETHER_DOWN_GAP_MS = 800L
        private const val TOGETHER_TOTAL_MS = 1600L
        private const val SEQUENCE_GAP_MS = 2000L
        private const val SEQUENCE_OVERLAP_MS = 150L
        // How long to keep the tap buffer valid for an in-progress sequence.
        private const val SEQUENCE_WAIT_MS = 2000L
        // Disambiguation: when a tap could be a single press or the start of a
        // longer shortcut, wait this long for the next key before firing single.
        private const val DISAMBIGUATION_MS = 500L
        private const val POST_FIRE_SUPPRESS_MS = 550L
        private const val COOLDOWN_MS = 400L
        // A "sloppy chord" (second key pressed right after the first was
        // released) is still treated as together up to this gap.
        private const val TOGETHER_SLOP_MS = 350L
        private const val WAKELOCK_MS = 2000L
        // OriginOS never delivers POWER to accessibility, and Vol Up + Power
        // opens the Vivo power menu instead of turning the screen off. Watch
        // for that window, dismiss it and run the matching shortcut.
        private const val POWER_MENU_DEBOUNCE_MS = 1500L
        // Dismiss the Vivo power menu quickly, then run UI actions as soon as
        // the menu's closing window event arrives (with a fallback timer).
        private const val POWER_MENU_DISMISS_DELAY_MS = 60L
        private const val POWER_MENU_ACTION_FALLBACK_MS = 280L
        private const val POWER_MENU_MIN_DISMISS_MS = 40L
        private const val POWER_CHORD_CLAIM_WINDOW_MS = 1600L
        private const val MAX_WINDOW_LOG = 6

        @Volatile
        private var lastPowerChordClaimMs = 0L

        @Volatile
        private var activeInstance: PowerButtonAccessibilityService? = null

        /**
         * Shared debounce between the power-menu window path and the
         * screen-on/off receiver path. Returns true only for the first caller
         * within [windowMs], so one physical Vol+Power gesture runs once.
         */
        @Synchronized
        fun claimPowerChord(
            nowMs: Long = SystemClock.uptimeMillis(),
            windowMs: Long = POWER_CHORD_CLAIM_WINDOW_MS,
        ): Boolean {
            if (lastPowerChordClaimMs != 0L && nowMs - lastPowerChordClaimMs < windowMs) {
                return false
            }
            lastPowerChordClaimMs = nowMs
            return true
        }

        /**
         * Tells the running matcher that an inferred POWER gesture (chord or
         * sequence from the screen change) already claimed this physical
         * press, so any in-flight volume-only gesture is dropped.
         */
        fun suppressAfterInferredPower() {
            activeInstance?.suppressInferredPowerGesture()
        }
    }

    private data class Tap(val key: String, val downMs: Long, val upMs: Long)

    private val handler = Handler(Looper.getMainLooper())
    private val downTimes = LinkedHashMap<String, Long>()
    private val consumedKeys = mutableSetOf<String>()
    private val taps = mutableListOf<Tap>()
    private val longTimers = mutableMapOf<String, Runnable>()
    private var sequenceWait: Runnable? = null
    private var shortcuts: List<ShortcutConfig> = emptyList()
    private var allShortcutKeys: Set<String> = emptySet()
    private var fired = false
    private var cooldownUntilMs = 0L
    private var suppressUntilMs = 0L
    private val suppressedKeys = mutableSetOf<String>()
    private var wakeLock: PowerManager.WakeLock? = null
    private var lastDebugSignature: String? = null
    private val screenOffReceiver = PowerScreenReceiver()
    private var screenOffReceiverRegistered = false
    private var powerMenuBusyUntilMs = 0L
    private var powerMenuDismissRunnable: Runnable? = null
    private var powerMenuActionRunnable: Runnable? = null
    private var powerMenuAwaitingDismiss = false
    private var powerMenuDismissSentMs = 0L
    private var pendingPowerShortcut: ShortcutConfig? = null
    private var pendingPowerDetectedAt = 0L

    /** Best-effort state of the notification/quick-settings shade for toggle actions. */
    @Volatile
    var shadeExpanded: Boolean = false
        private set

    override fun onServiceConnected() {
        super.onServiceConnected()
        val info = serviceInfo ?: AccessibilityServiceInfo()
        info.flags = info.flags or
            AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS or
            AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS or
            AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS
        info.eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        info.feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
        info.notificationTimeout = 10
        serviceInfo = info

        ActionExecutor.accessibilityService = this
        activeInstance = this
        registerScreenOffReceiver()
        reloadShortcuts()
        Log.i(TAG, "Service connected; ${shortcuts.size} shortcuts loaded")
        saveDebugEvent("Service Connected", "Connected", "Listening for button sequences")
    }

    private fun registerScreenOffReceiver() {
        if (screenOffReceiverRegistered) return
        try {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(screenOffReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(screenOffReceiver, filter)
            }
            screenOffReceiverRegistered = true
            Log.i(TAG, "Screen on/off receiver registered (power chord inference)")
        } catch (e: Exception) {
            Log.w(TAG, "Failed to register screen-off receiver: ${e.message}")
        }
    }

    override fun onUnbind(intent: Intent?): Boolean {
        teardownServiceState()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        teardownServiceState()
        super.onDestroy()
    }

    private fun teardownServiceState() {
        clearAllTimers()
        if (screenOffReceiverRegistered) {
            runCatching { unregisterReceiver(screenOffReceiver) }
            screenOffReceiverRegistered = false
        }
        if (activeInstance === this) activeInstance = null
        if (ActionExecutor.accessibilityService === this) {
            ActionExecutor.accessibilityService = null
        }
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    // ── Configuration ──────────────────────────────────────────────────────

    private fun reloadShortcuts() {
        shortcuts = ShortcutStore.getShortcuts(this).filter { it.enabled }
        allShortcutKeys = shortcuts.flatMap { it.keys }.toSet()
    }

    private fun isRecording(): Boolean =
        getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
            .getBoolean("hardware_recording", false)

    private fun isInteractive(): Boolean =
        (getSystemService(Context.POWER_SERVICE) as? PowerManager)?.isInteractive ?: true

    private fun usesPower(): Boolean =
        shortcuts.any { it.keys.contains(TriggerKeys.POWER) }

    // ── Event entry point ──────────────────────────────────────────────────

    override fun onKeyEvent(event: KeyEvent): Boolean {
        // Named built-in keys always work. For connected external devices,
        // capture any keycode so only buttons actually pressed while
        // recording appear in the editor (no hardcoded key whitelist).
        val key = TriggerKeys.fromKeyCode(event.keyCode)
            ?: if (event.device?.isVirtual == false) TriggerKeys.dynamicKey(event.keyCode)
            else return super.onKeyEvent(event)
        val isDown = event.action == KeyEvent.ACTION_DOWN
        val isUp = event.action == KeyEvent.ACTION_UP
        if (!isDown && !isUp) return super.onKeyEvent(event)

        // Emit only the initial DOWN during hardware recording; auto-repeat
        // would otherwise add duplicate steps to a recorded sequence.
        if (!isDown || event.repeatCount == 0) {
            emitHardwareEvent(key, if (isDown) "down" else "up")
        }
        if (isDown) {
            // Keep the original down time while a key auto-repeats so hold
            // duration stays accurate for the power-gesture inference.
            if (event.repeatCount == 0) KeyActivityTracker.onDown(key)
        } else {
            KeyActivityTracker.onUp(key)
        }

        if (isRecording() || ShortcutStore.isPaused(this)) return false

        val now = SystemClock.uptimeMillis()
        if (isDown && downTimes.isEmpty()) reloadShortcuts()
        if (key !in allShortcutKeys) return false

        return if (isDown) onKeyDown(key, event.repeatCount, now)
        else onKeyUp(key, now)
    }

    private fun emitHardwareEvent(key: String, action: String) {
        if (!isRecording()) return
        HardwareKeyBus.emit(
            JSONObject().apply {
                put("action", action)
                put("key", key)
                put("timeMs", SystemClock.uptimeMillis())
            }.toString()
        )
    }

    // ── Key DOWN ──────────────────────────────────────────────────────────

    private fun onKeyDown(key: String, repeatCount: Int, now: Long): Boolean {
        Log.i(TAG, "DOWN key=$key repeat=$repeatCount down=${downTimes.keys} taps=${taps.map { it.key }} fired=$fired suppressed=$suppressedKeys suppressUntil=${suppressUntilMs>now}")
        // Screen off / locked: never consume POWER so the system can wake the
        // screen (power chords are inferred by PowerScreenReceiver). Volume
        // keys still run through the matcher so shortcuts keep working while
        // the phone is locked and the display is off.
        if (!isInteractive() && key == TriggerKeys.POWER) return false
        if (key == TriggerKeys.POWER) {
            KeyActivityTracker.markPowerHandledByService(now)
        }

        // Post-fire suppression: swallow ONLY the trailing events of keys
        // that were held when the shortcut fired, so the target app doesn't
        // receive phantom presses. A brand-new press starts a fresh gesture
        // (the old suppression must not eat it).
        if (now < suppressUntilMs && key in suppressedKeys) {
            if (repeatCount == 0 && key !in downTimes) {
                // Genuine new press: drop suppression for this key and start fresh.
                suppressedKeys.remove(key)
                if (suppressedKeys.isEmpty()) suppressUntilMs = 0L
                if (fired) finishGesture()
                // fall through to normal handling below
            } else {
                Log.i(TAG, "DOWN key=$key swallowed by post-fire suppression repeat=$repeatCount")
                if (repeatCount == 0) {
                    downTimes[key] = now
                    consumedKeys.add(key)
                }
                return true
            }
        }

        if (repeatCount > 0) {
            // Auto-repeat: suppress only while a chord/hold is in progress,
            // so normal volume repeat still works.
            return consumedKeys.contains(key) || downTimes.size > 1
        }

        if (now < cooldownUntilMs) return false

        if (downTimes.isEmpty()) {
            if (sequenceWait != null) {
                // A tap arrived while a multi-key shortcut was waiting:
                // keep the earlier taps, this may be the next step.
                cancelSequenceWait()
            } else if (!shouldPreserveBuffer(now)) {
                taps.clear()
                consumedKeys.clear()
            }
        }

        downTimes[key] = now

        val consume = when {
            downTimes.size > 1 -> true // chord partner key
            key == TriggerKeys.POWER -> usesPower()
            else -> false // normal volume press passes through
        }
        if (consume) consumedKeys.add(key)

        saveDebugEvent(
            "android.hardware",
            key,
            "DOWN held=[${downTimes.keys.joinToString("+")}] consumed=$consume",
            force = true
        )

        // A chord takes precedence over a single-key long press.
        if (downTimes.size > 1) cancelSingleLongTimers()
        armLongPressTimers(now)
        return consume
    }

    // ── Key UP ────────────────────────────────────────────────────────────

    private fun onKeyUp(key: String, now: Long): Boolean {
        val downAt = downTimes.remove(key)
        val consumed = consumedKeys.contains(key)

        if (downAt == null) {
            // Key was never tracked (e.g. trailing UP after fire cleared downTimes,
            // or pressed during cooldown): clean up post-fire state and pass through.
            Log.i(TAG, "UP key=$key untracked consumed=$consumed fired=$fired suppressed=$suppressedKeys")
            if (key in suppressedKeys) {
                suppressedKeys.remove(key)
                if (suppressedKeys.isEmpty()) suppressUntilMs = 0L
            }
            consumedKeys.remove(key)
            if (fired && downTimes.isEmpty()) finishGesture()
            return consumed
        }

        cancelUnsatisfiedLongTimers()
        taps.add(Tap(key, downAt, now))
        saveDebugEvent(
            "android.hardware",
            key,
            "UP held=[${downTimes.keys.joinToString("+")}] taps=${taps.size}",
            force = true
        )

        // Suppression window after firing: drop trailing events of the keys
        // held at fire time, keep bookkeeping paired.
        if (now < suppressUntilMs && key in suppressedKeys) {
            if (downTimes.isEmpty()) finishGesture()
            return consumed
        }

        if (fired) {
            if (downTimes.isEmpty()) finishGesture()
            return consumed
        }

        if (now < cooldownUntilMs) {
            if (downTimes.isEmpty()) finishGesture()
            return consumed
        }

        if (downTimes.isNotEmpty()) {
            // Chord still in progress: consume only keys we consumed on DOWN.
            return consumed
        }

        val ordered = taps.map { it.key }
        val canContinue = canContinueGesture(ordered)
        // While a longer multi-key shortcut could still complete, defer a
        // plain single-press match (a sequence starting with the same key
        // would otherwise be impossible to trigger).
        val matched = matchReleaseCandidates(now, deferSinglePress = canContinue)
        val gapInfo = if (taps.size >= 2) " gap=${taps.maxOf{it.downMs}-taps.minOf{it.upMs}} downSpan=${taps.maxOf{it.downMs}-taps.minOf{it.downMs}}" else " held=${now - (taps.lastOrNull()?.downMs ?: now)}"
        Log.i(TAG, "UP key=$key ordered=$ordered canContinue=$canContinue matched=${matched?.name} taps=${taps.size} down=${downTimes.keys}$gapInfo")
        if (matched != null) {
            fire(matched)
            return consumed
        }
        if (canContinue) {
            scheduleSequenceWait()
            Log.i(TAG, "Deferred wait ${DISAMBIGUATION_MS}ms for $ordered")
            return consumed
        }

        val singlePowerTap = consumed &&
            key == TriggerKeys.POWER &&
            taps.size == 1 &&
            taps.first().key == TriggerKeys.POWER
        finishGesture()
        if (singlePowerTap) {
            performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
            saveDebugEvent("android.hardware", "KEYCODE_POWER", "Short tap -> locked")
        }
        return consumed
    }

    // ── Long-press timers ─────────────────────────────────────────────────

    private fun armLongPressTimers(now: Long) {
        for (shortcut in shortcuts) {
            if (longTimers.containsKey(shortcut.id)) continue
            val delay = when (shortcut.mode) {
                ShortcutModes.SINGLE_LONG -> {
                    if (downTimes.size != 1 || shortcut.keys.size != 1) continue
                    val downAt = downTimes[shortcut.keys.first()] ?: continue
                    (downAt + LONG_PRESS_MS - now).coerceAtLeast(40L)
                }
                ShortcutModes.LONG_TOGETHER -> {
                    if (downTimes.size < 2 || shortcut.keys.size < 2) continue
                    if (!shortcut.keys.toSet().all { it in downTimes }) continue
                    val lastDown = shortcut.keys.maxOf { downTimes[it] ?: now }
                    (lastDown + LONG_PRESS_MS - now).coerceAtLeast(40L)
                }
                else -> continue
            }

            val timer = Runnable {
                longTimers.remove(shortcut.id)
                if (fired || SystemClock.uptimeMillis() < cooldownUntilMs) return@Runnable
                if (!shortcuts.any { it.id == shortcut.id && it.enabled }) return@Runnable
                if (!shortcut.keys.toSet().all { it in downTimes }) return@Runnable
                Log.i(TAG, "Long-press matched: ${shortcut.name}")
                fire(shortcut)
            }
            longTimers[shortcut.id] = timer
            handler.postDelayed(timer, delay)
            Log.d(TAG, "Armed ${shortcut.mode} [${shortcut.keys}] in ${delay}ms")
        }
    }

    private fun cancelSingleLongTimers() {
        val ids = longTimers.keys.filter { id ->
            shortcuts.firstOrNull { it.id == id }?.mode == ShortcutModes.SINGLE_LONG
        }
        ids.forEach { id ->
            longTimers.remove(id)?.let { handler.removeCallbacks(it) }
        }
    }

    private fun cancelUnsatisfiedLongTimers() {
        val stale = longTimers.keys.filter { id ->
            val sc = shortcuts.firstOrNull { it.id == id }
            sc == null || !sc.keys.toSet().all { it in downTimes }
        }
        stale.forEach { id ->
            longTimers.remove(id)?.let { handler.removeCallbacks(it) }
        }
    }

    // ── Matching ─────────────────────────────────────────────────────────

    /**
     * True when the taps so far could still become a longer shortcut:
     * a prefix of an IN_SEQUENCE shortcut, or a subset of a together chord.
     * While true, the tap buffer is preserved across gestures.
     */
    private fun canContinueGesture(ordered: List<String>): Boolean {
        if (ordered.isEmpty()) return false
        val set = ordered.toSet()
        return shortcuts.any { s ->
            when (s.mode) {
                ShortcutModes.IN_SEQUENCE ->
                    s.keys.size > ordered.size && s.keys.take(ordered.size) == ordered
                ShortcutModes.SHORT_TOGETHER, ShortcutModes.LONG_TOGETHER ->
                    s.keys.size > set.size && s.keys.toSet().containsAll(set)
                else -> false
            }
        }
    }

    private fun shouldPreserveBuffer(now: Long): Boolean {
        if (taps.isEmpty()) return false
        if (now - taps.last().upMs > SEQUENCE_WAIT_MS) return false
        return canContinueGesture(taps.map { it.key })
    }

    /** True when the current taps are a prefix of an IN_SEQUENCE shortcut. */
    private fun hasSequenceContinuation(ordered: List<String>): Boolean {
        if (ordered.isEmpty()) return false
        return shortcuts.any { s ->
            s.mode == ShortcutModes.IN_SEQUENCE &&
                s.keys.size > ordered.size &&
                s.keys.take(ordered.size) == ordered
        }
    }

    private fun matchReleaseCandidates(
        now: Long,
        deferSinglePress: Boolean,
    ): ShortcutConfig? {
        val ordered = taps.map { it.key }
        val unique = ordered.toSet()
        val firstDown = taps.minOf { it.downMs }
        val lastDown = taps.maxOf { it.downMs }
        val minUp = taps.minOf { it.upMs }
        val allShort = taps.all { (it.upMs - it.downMs) <= SHORT_MAX_MS }
        val noRepeats = ordered.distinct().size == ordered.size
        // Every key held at the same moment?
        val overlapped = taps.size >= 2 && lastDown < minUp
        // How long ALL keys were held simultaneously.
        val overlapMs = if (overlapped) minUp - lastDown else 0L
        // Released-then-pressed within a few ms: a sloppy chord, used only
        // when no sequence mapping matches the same taps.
        val sloppyTogether = taps.size >= 2 && (lastDown - minUp) <= TOGETHER_SLOP_MS
        val singleHeldMs = if (taps.size == 1) taps.first().upMs - taps.first().downMs else 0L

        // A complete sequence takes priority over every single-key fallback.
        // A deliberate second tap can easily land in the release-time "long"
        // window of the second key (or compete with a single press on the
        // first key), which previously fired that action and dropped the
        // configured sequence entirely. Overlapped taps remain chord-first.
        val sequence = shortcuts.filter { s ->
            s.mode == ShortcutModes.IN_SEQUENCE &&
                s.keys.size >= 2 &&
                ordered == s.keys &&
                taps.zipWithNext().all { (a, b) ->
                    val gap = b.downMs - a.upMs
                    gap >= -SEQUENCE_OVERLAP_MS && gap <= SEQUENCE_GAP_MS
                }
        }
        val bestSequence = sequence.maxByOrNull { it.keys.size }
        if (bestSequence != null && !overlapped) return bestSequence

        // 1) Long-press fallbacks (the hold timer normally fires first; this
        //    catches releases a few ms early).
        //    When no SHORT shortcut competes for the same keys, accept a
        //    much shorter hold: there is nothing to disambiguate against.
        val hasShortTogether = shortcuts.any {
            it.mode == ShortcutModes.SHORT_TOGETHER && it.keys.toSet() == unique
        }
        val hasSinglePress = shortcuts.any {
            it.mode == ShortcutModes.SINGLE_PRESS && it.keys.toSet() == unique
        }
        val longTogetherMin = if (hasShortTogether) LONG_RELEASE_MIN_MS else 100L
        val singleLongMin = if (hasSinglePress) LONG_RELEASE_MIN_MS else 250L

        val longMatch = shortcuts
            .filter { s ->
                when (s.mode) {
                    ShortcutModes.SINGLE_LONG ->
                        s.keys.size == 1 && ordered == s.keys &&
                            singleHeldMs >= singleLongMin
                    ShortcutModes.LONG_TOGETHER ->
                        s.keys.size >= 2 && noRepeats && overlapped &&
                            unique == s.keys.toSet() &&
                            overlapMs >= longTogetherMin
                    else -> false
                }
            }
            .maxByOrNull { it.keys.size }
        if (longMatch != null) return longMatch

        val shortTogether = shortcuts.filter { s ->
            s.mode == ShortcutModes.SHORT_TOGETHER &&
                s.keys.size >= 2 && noRepeats &&
                unique == s.keys.toSet() &&
                (lastDown - firstDown) <= TOGETHER_DOWN_GAP_MS &&
                (now - firstDown) <= TOGETHER_TOTAL_MS
        }
        val single = if (deferSinglePress) {
            null
        } else {
            shortcuts.firstOrNull { s ->
                s.mode == ShortcutModes.SINGLE_PRESS &&
                    s.keys.size == 1 && ordered == s.keys && allShort
            }
        }

        val bestTogether = shortTogether.maxByOrNull { it.keys.size }

        // Keys actually held together are a chord. Keys tapped one after
        // another are a sequence when a sequence mapping matches; a quick
        // release-then-press still counts as a sloppy chord only when no
        // sequence mapping competes.
        return when {
            overlapped -> bestTogether ?: bestSequence ?: single
            bestSequence != null -> bestSequence
            bestTogether != null && sloppyTogether -> bestTogether
            else -> single
        }
    }

    private fun scheduleSequenceWait() {
        cancelSequenceWait()
        // A single-press shortcut on the first key of a configured sequence
        // must not fire before the full sequence gap elapses; otherwise the
        // sequence action is unreachable whenever the second tap is slower
        // than DISAMBIGUATION_MS.
        val waitMs = if (hasSequenceContinuation(taps.map { it.key })) {
            SEQUENCE_GAP_MS
        } else {
            DISAMBIGUATION_MS
        }
        val runnable = Runnable {
            sequenceWait = null
            if (fired || downTimes.isNotEmpty() || taps.isEmpty()) return@Runnable
            // The longer gesture never came: run a deferred single press
            // instead of silently dropping it.
            val fallback = matchReleaseCandidates(
                SystemClock.uptimeMillis(), deferSinglePress = false
            )
            Log.i(TAG, "Disambiguation wait (${waitMs}ms) fired fallback=${fallback?.name} taps=${taps.map { it.key }}")
            if (fallback != null) {
                fire(fallback)
            } else {
                finishGesture()
            }
        }
        sequenceWait = runnable
        handler.postDelayed(runnable, waitMs)
    }

    // ── Firing / cleanup ─────────────────────────────────────────────────

    private fun fire(shortcut: ShortcutConfig) {
        fired = true
        val now = SystemClock.uptimeMillis()
        cooldownUntilMs = now + COOLDOWN_MS
        suppressUntilMs = now + POST_FIRE_SUPPRESS_MS
        suppressedKeys.clear()
        suppressedKeys.addAll(downTimes.keys)
        clearLongTimers()
        cancelSequenceWait()
        taps.clear()
        acquiredWakeLock()
        ActionExecutor.executeRespectingLock(this, shortcut, "button combo")
        // Reset gesture state immediately so the next press starts clean.
        fired = false
        downTimes.clear()
        suppressedKeys.clear()
        cooldownUntilMs = 0L
        suppressUntilMs = 0L
        saveDebugEvent(
            "Combo",
            shortcut.name,
            "${shortcut.mode} [${shortcut.keys.joinToString("+")}]",
            force = true
        )
    }

    private fun finishGesture() {
        clearLongTimers()
        cancelSequenceWait()
        downTimes.clear()
        consumedKeys.clear()
        suppressedKeys.clear()
        taps.clear()
        fired = false
    }

    private fun clearLongTimers() {
        longTimers.values.forEach { handler.removeCallbacks(it) }
        longTimers.clear()
    }

    private fun cancelSequenceWait() {
        sequenceWait?.let { handler.removeCallbacks(it) }
        sequenceWait = null
    }

    private fun clearAllTimers() {
        clearLongTimers()
        cancelSequenceWait()
        cancelPowerMenuCallbacks()
        powerMenuAwaitingDismiss = false
        pendingPowerShortcut = null
    }

    private fun cancelPowerMenuCallbacks() {
        powerMenuDismissRunnable?.let { handler.removeCallbacks(it) }
        powerMenuDismissRunnable = null
        powerMenuActionRunnable?.let { handler.removeCallbacks(it) }
        powerMenuActionRunnable = null
    }

    /**
     * Drops any in-flight/pending volume-only gesture because the
     * screen-change path already claimed this physical press as a POWER
     * chord or sequence. Trailing key-up events of held keys are swallowed
     * by the regular post-fire suppression window.
     */
    private fun suppressInferredPowerGesture() {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            applyInferredPowerSuppression()
        } else {
            handler.post { applyInferredPowerSuppression() }
        }
    }

    private fun applyInferredPowerSuppression() {
        clearLongTimers()
        cancelSequenceWait()
        val now = SystemClock.uptimeMillis()
        suppressedKeys.clear()
        suppressedKeys.addAll(downTimes.keys)
        taps.clear()
        fired = false
        cooldownUntilMs = 0L
        suppressUntilMs = now + POST_FIRE_SUPPRESS_MS
    }

    private fun acquiredWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            if (wakeLock == null) {
                wakeLock = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK, "KeyShift:Shortcut"
                ).apply { setReferenceCounted(false) }
            }
            wakeLock?.acquire(WAKELOCK_MS)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to acquire wakeLock", e)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        // Key filtering delivers onKeyEvent without window inspection; only
        // window-state changes are requested so we can spot the Vivo power menu.
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString().orEmpty()
        val cls = event.className?.toString().orEmpty()
        val text = event.text.joinToString(" ")
            .replace('\n', ' ')
            .take(160)
        recordWindowEvent(pkg, cls, text)
        if (pkg == "com.android.systemui" && (
            cls.contains("NotificationShade", true) ||
                cls.contains("NotificationPanel", true) ||
                cls.contains("QuickSettings", true) ||
                (cls.contains("StatusBarWindow", true) && text.isNotEmpty())
        )) {
            shadeExpanded = true
        } else if (pkg != "com.android.systemui" && pkg.isNotEmpty()) {
            shadeExpanded = false
        }
        if (isVivoPowerMenu(pkg, cls, text)) {
            handlePowerMenuWindow()
            return
        }
        if (powerMenuAwaitingDismiss) {
            // The power menu is closing and another window has appeared:
            // run the pending shortcut now (after a tiny settle window)
            // instead of waiting for the fallback timer.
            val now = SystemClock.uptimeMillis()
            val sinceDismiss = now - powerMenuDismissSentMs
            if (sinceDismiss >= POWER_MENU_MIN_DISMISS_MS) {
                completePendingPowerAction("window")
            } else {
                schedulePendingPowerCompletion(POWER_MENU_MIN_DISMISS_MS - sinceDismiss, "window")
            }
        }
    }

    private fun isVivoPowerMenu(pkg: String, cls: String, text: String): Boolean {
        if (cls.contains("GlobalActions", ignoreCase = true) ||
            text.contains("GlobalActions", ignoreCase = true)
        ) return true
        val fromSystemUi = pkg == "com.vivo.systemuiplugin" || pkg == "com.android.systemui"
        if (!fromSystemUi) return false
        return text.contains("Power off", ignoreCase = true) ||
            text.contains("Swipe to power off", ignoreCase = true) ||
            text.contains("Swipe to restart", ignoreCase = true)
    }

    private fun handlePowerMenuWindow() {
        val now = SystemClock.uptimeMillis()
        if (now < powerMenuBusyUntilMs) return
        // Works on the lock screen too: executeRespectingLock decides whether
        // the action can run directly or needs an unlock prompt.
        if (isRecording() || ShortcutStore.isPaused(this)) return
        reloadShortcuts()
        // Prefer a matching sequence when the volume key was already released
        // before the menu appeared; otherwise the power menu itself is strong
        // evidence of Vol Up + Power pressed together.
        val gesture = PowerGestureClassifier.classify(
            shortcuts = shortcuts,
            nowMs = now,
            heldVolumeDownMs = KeyActivityTracker.heldVolumeDownMs(),
            recentVolumeTaps = KeyActivityTracker.recentVolumeTaps(
                now,
                PowerGestureClassifier.SEQUENCE_GAP_MS,
            ),
        )
        val shortcut = gesture?.shortcut ?: shortcuts.firstOrNull { s ->
            s.enabled &&
                s.mode == ShortcutModes.SHORT_TOGETHER &&
                s.keys.toSet() == setOf(TriggerKeys.POWER, TriggerKeys.VOLUME_UP)
        } ?: return
        // If the screen-on/off receiver already claimed this gesture, still
        // dismiss the menu but do not run the shortcut a second time.
        val claimed = claimPowerChord(now, POWER_CHORD_CLAIM_WINDOW_MS)
        if (!claimed) Log.i(TAG, "Power menu chord already handled by another path")

        powerMenuBusyUntilMs = now + POWER_MENU_DEBOUNCE_MS
        cancelPowerMenuCallbacks()
        pendingPowerShortcut = if (claimed) shortcut else null
        pendingPowerDetectedAt = now
        powerMenuAwaitingDismiss = false
        saveDebugEvent(
            "power-menu",
            "VivoGlobalActions",
            if (claimed) "Dismissing menu for ${shortcut.name}"
            else "Dismissing menu (chord already handled)",
            force = true
        )

        // Flashlight, ringer, vibrate, media, volume… need no visible screen:
        // start them right now while the menu is being dismissed in parallel.
        if (claimed && !ActionExecutor.needsVisibleScreen(shortcut.action)) {
            completePendingPowerAction("parallel")
        }

        val dismiss = Runnable {
            powerMenuDismissRunnable = null
            if (ShortcutStore.isPaused(this)) {
                pendingPowerShortcut = null
                return@Runnable
            }
            acquiredWakeLock()
            performGlobalAction(GLOBAL_ACTION_BACK)
            powerMenuDismissSentMs = SystemClock.uptimeMillis()
            if (pendingPowerShortcut != null) {
                powerMenuAwaitingDismiss = true
                schedulePendingPowerCompletion(POWER_MENU_ACTION_FALLBACK_MS, "fallback")
            }
        }
        powerMenuDismissRunnable = dismiss
        handler.postDelayed(dismiss, POWER_MENU_DISMISS_DELAY_MS)
    }

    /** Schedules completion of the pending power-menu shortcut, replacing any prior timer. */
    private fun schedulePendingPowerCompletion(delayMs: Long, reason: String) {
        powerMenuActionRunnable?.let { handler.removeCallbacks(it) }
        val runnable = Runnable {
            powerMenuActionRunnable = null
            if (!powerMenuAwaitingDismiss) return@Runnable
            completePendingPowerAction(reason)
        }
        powerMenuActionRunnable = runnable
        handler.postDelayed(runnable, delayMs.coerceAtLeast(0L))
    }

    /** Runs (at most once) the shortcut captured when the power menu appeared. */
    private fun completePendingPowerAction(how: String) {
        val shortcut = pendingPowerShortcut
        pendingPowerShortcut = null
        powerMenuAwaitingDismiss = false
        powerMenuActionRunnable?.let { handler.removeCallbacks(it) }
        powerMenuActionRunnable = null
        if (shortcut == null) return
        if (ShortcutStore.isPaused(this)) return
        val now = SystemClock.uptimeMillis()
        val elapsed = (now - pendingPowerDetectedAt).coerceAtLeast(0L)
        acquiredWakeLock()
        // Drop any volume-only gesture that started alongside this chord.
        applyInferredPowerSuppression()
        val result = ActionExecutor.executeRespectingLock(this, shortcut, "power menu chord")
        Log.i(TAG, "Power menu chord ${shortcut.name} after +${elapsed}ms ($how) -> $result")
        saveDebugEvent(
            "Combo",
            shortcut.name,
            "${shortcut.mode} [${shortcut.keys.joinToString("+")}] via power menu (+${elapsed}ms)",
            force = true
        )
    }

    private var lastWindowLogAt = 0L

    private fun recordWindowEvent(pkg: String, cls: String, text: String) {
        // Settings generates a burst of window events; avoid main-thread
        // SharedPreferences churn that can stall the accessibility service.
        if (pkg == "com.android.settings") return
        val now = SystemClock.uptimeMillis()
        if (now - lastWindowLogAt < 350L) return
        lastWindowLogAt = now
        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        val prefs = getSharedPreferences(DEBUG_PREFS, Context.MODE_PRIVATE)
        val prior = prefs.getString("window_log", "") ?: ""
        val entries = (if (prior.isEmpty()) emptyList() else prior.split('\n'))
            .plus("$timeStr ${pkg.ifEmpty { "?" }}/${cls.substringAfterLast('.', cls).ifEmpty { "?" }} ${text.take(60)}")
            .takeLast(MAX_WINDOW_LOG)
        prefs.edit()
            .putString("window_log", entries.joinToString("\n"))
            .putString("last_window_pkg", pkg)
            .putString("last_window_class", cls)
            .putString("last_window_text", text)
            .putString("last_window_time", timeStr)
            .apply()
    }

    override fun onInterrupt() {
        clearAllTimers()
        Log.i(TAG, "Service interrupted")
    }

    private fun saveDebugEvent(pkg: String, className: String, text: String, force: Boolean = false) {
        val signature = "$pkg|$className|$text"
        if (!force && signature == lastDebugSignature) return
        lastDebugSignature = signature
        val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        getSharedPreferences(DEBUG_PREFS, Context.MODE_PRIVATE).edit()
            .putString("last_event_pkg", pkg)
            .putString("last_event_class", className)
            .putString("last_event_text", text)
            .putString("last_event_time", timeStr)
            .apply()
    }
}
