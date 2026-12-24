package com.example.power_remapper_app_new

/** Grouped catalogue of every permission-free (🟢) action from Key Mapper's list. */
data class ActionDef(
    val id: String,
    val label: String,
    val group: String,
    val paramHint: String? = null,
)

object ActionCatalog {
    const val GROUP_APPS = "Apps"
    const val GROUP_NAVIGATION = "Navigation"
    const val GROUP_FLASHLIGHT = "Flashlight"
    const val GROUP_VOLUME = "Volume"
    const val GROUP_DISPLAY = "Display"
    const val GROUP_MEDIA = "Media"
    const val GROUP_INTERFACE = "Interface"
    const val GROUP_KEYBOARD = "Keyboard"
    const val GROUP_PHONE = "Phone"
    const val GROUP_NOTIFICATIONS = "Notifications"
    const val GROUP_SPECIAL = "Special"
    const val GROUP_VARIABLES = "Variables"

    val GROUPS = listOf(
        GROUP_APPS, GROUP_NAVIGATION, GROUP_FLASHLIGHT, GROUP_VOLUME,
        GROUP_DISPLAY, GROUP_MEDIA, GROUP_INTERFACE, GROUP_KEYBOARD,
        GROUP_PHONE, GROUP_NOTIFICATIONS, GROUP_SPECIAL, GROUP_VARIABLES,
    )

    val ACTIONS = listOf(
        // Apps
        ActionDef(ShortcutActions.OPEN_APP, "Open KeyShift", GROUP_APPS),
        ActionDef(ShortcutActions.LAUNCH_APP, "Launch app", GROUP_APPS),
        ActionDef(ShortcutActions.LAUNCH_APP_SHORTCUT, "Launch app shortcut", GROUP_APPS, "Activity class (optional)"),
        ActionDef(ShortcutActions.OPEN_URL, "Open URL", GROUP_APPS, "https://..."),
        ActionDef(ShortcutActions.SEND_INTENT, "Send intent", GROUP_APPS, "android.intent.action..."),
        ActionDef(ShortcutActions.LAUNCH_VOICE_ASSISTANT, "Launch voice assistant", GROUP_APPS),
        ActionDef(ShortcutActions.LAUNCH_DEVICE_ASSISTANT, "Launch device assistant", GROUP_APPS),
        ActionDef(ShortcutActions.OPEN_CAMERA, "Open camera", GROUP_APPS),
        ActionDef(ShortcutActions.OPEN_SETTINGS, "Open settings", GROUP_APPS),

        // Navigation
        ActionDef(ShortcutActions.EXPAND_NOTIFICATIONS, "Expand notification drawer", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.TOGGLE_NOTIFICATIONS, "Toggle notification drawer", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.EXPAND_QUICK_SETTINGS, "Expand quick settings", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.TOGGLE_QUICK_SETTINGS, "Toggle quick settings drawer", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.GO_BACK, "Go back", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.GO_HOME, "Go home", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.OPEN_RECENTS, "Open recents", GROUP_NAVIGATION),
        ActionDef(ShortcutActions.GO_LAST_APP, "Go to last app", GROUP_NAVIGATION),

        // Flashlight
        ActionDef(ShortcutActions.FLASHLIGHT_TOGGLE, "Toggle flashlight", GROUP_FLASHLIGHT),
        ActionDef(ShortcutActions.FLASHLIGHT_ON, "Enable flashlight", GROUP_FLASHLIGHT),
        ActionDef(ShortcutActions.FLASHLIGHT_OFF, "Disable flashlight", GROUP_FLASHLIGHT),
        ActionDef(ShortcutActions.FLASHLIGHT_BRIGHTNESS, "Change flashlight brightness", GROUP_FLASHLIGHT),

        // Volume & ringer
        ActionDef(ShortcutActions.VOLUME_UP, "Volume up", GROUP_VOLUME),
        ActionDef(ShortcutActions.VOLUME_DOWN, "Volume down", GROUP_VOLUME),
        ActionDef(ShortcutActions.SHOW_VOLUME_DIALOG, "Show volume dialog", GROUP_VOLUME),
        ActionDef(ShortcutActions.INCREASE_STREAM, "Increase stream", GROUP_VOLUME),
        ActionDef(ShortcutActions.DECREASE_STREAM, "Decrease stream", GROUP_VOLUME),
        ActionDef(ShortcutActions.CYCLE_RINGER, "Cycle ringer modes (Normal, Vibrate, Silent)", GROUP_VOLUME),
        ActionDef(ShortcutActions.CHANGE_RINGER, "Change ringer mode", GROUP_VOLUME, "ring / vibrate / silent"),
        ActionDef(ShortcutActions.CYCLE_RINGER_NORMAL_VIBRATE, "Cycle ringer modes (Normal, Vibrate)", GROUP_VOLUME),
        ActionDef(ShortcutActions.RINGER_VIBRATE, "Vibrate", GROUP_VOLUME),
        ActionDef(ShortcutActions.RINGER_RING, "Ring", GROUP_VOLUME),
        ActionDef(ShortcutActions.RINGER_SILENT, "Silent", GROUP_VOLUME),
        ActionDef(ShortcutActions.UNMUTE_VOLUME, "Unmute volume", GROUP_VOLUME),
        ActionDef(ShortcutActions.MUTE_VOLUME, "Mute volume", GROUP_VOLUME),
        ActionDef(ShortcutActions.TOGGLE_MUTE, "Toggle mute", GROUP_VOLUME),
        ActionDef(ShortcutActions.MUTE_MIC, "Mute microphone", GROUP_VOLUME),
        ActionDef(ShortcutActions.UNMUTE_MIC, "Unmute microphone", GROUP_VOLUME),
        ActionDef(ShortcutActions.TOGGLE_MUTE_MIC, "Toggle mute microphone", GROUP_VOLUME),

        // Display
        ActionDef(ShortcutActions.SCREENSHOT, "Screenshot", GROUP_DISPLAY),

        // Media
        ActionDef(ShortcutActions.PLAY_SOUND, "Play sound", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_PAUSE, "Pause media playback", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_PAUSE_APP, "Pause media playback for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_RESUME, "Resume media playback", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_RESUME_APP, "Resume media playback for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_PLAY_PAUSE, "Play/Pause media playback", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_PLAY_PAUSE_APP, "Play/Pause media playback for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_NEXT, "Next track", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_NEXT_APP, "Next track for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_PREVIOUS, "Previous track", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_PREVIOUS_APP, "Previous track for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_FAST_FORWARD, "Fast forward", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_FAST_FORWARD_APP, "Fast forward for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_REWIND, "Rewind", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_REWIND_APP, "Rewind for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_STOP, "Stop media", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_STOP_APP, "Stop media for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_STEP_FORWARD, "Step media forward", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_STEP_FORWARD_APP, "Step media forward for an app", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_STEP_BACKWARD, "Step media backward", GROUP_MEDIA),
        ActionDef(ShortcutActions.MEDIA_STEP_BACKWARD_APP, "Step media backward for an app", GROUP_MEDIA),

        // Interface
        ActionDef(ShortcutActions.LOCK_DEVICE, "Lock device", GROUP_INTERFACE),
        ActionDef(ShortcutActions.SLEEP_WAKE, "Sleep/wake device", GROUP_INTERFACE),
        ActionDef(ShortcutActions.SECURE_LOCK, "Secure lock device", GROUP_INTERFACE),

        // Keyboard
        ActionDef(ShortcutActions.CUT, "Cut", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.COPY, "Copy", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.PASTE, "Paste", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.MOVE_CURSOR, "Move cursor", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.SELECT_WORD, "Select word at cursor", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.SELECT_ALL, "Select all text", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.TOGGLE_KEYBOARD, "Toggle keyboard", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.SHOW_KEYBOARD, "Show keyboard", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.HIDE_KEYBOARD, "Hide keyboard", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.KEYBOARD_ENTER, "Keyboard enter/send", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.SWITCH_KEYBOARD, "Switch keyboard", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.CYCLE_KEYBOARD_LANGUAGE, "Cycle keyboard language", GROUP_KEYBOARD),
        ActionDef(ShortcutActions.CYCLE_KEYBOARDS, "Cycle through keyboards", GROUP_KEYBOARD),

        // Phone
        ActionDef(ShortcutActions.START_CALL, "Start phone call", GROUP_PHONE, "Phone number"),
        ActionDef(ShortcutActions.COMPOSE_SMS, "Compose SMS", GROUP_PHONE, "Phone number"),

        // Notifications
        ActionDef(ShortcutActions.SHOW_MESSAGE, "Show on-screen message", GROUP_NOTIFICATIONS, "Message text"),
        ActionDef(ShortcutActions.VIBRATE, "Vibrate", GROUP_NOTIFICATIONS),

        // Special
        ActionDef(ShortcutActions.DO_NOTHING, "Do nothing", GROUP_SPECIAL),

        // Variables
        ActionDef(ShortcutActions.SET_VARIABLE, "Set variable", GROUP_VARIABLES, "name=value"),
        ActionDef(ShortcutActions.MODIFY_VARIABLE, "Modify variable", GROUP_VARIABLES, "name=+1"),
    )
}
