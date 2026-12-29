package com.example.power_remapper_app_new

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.hardware.input.InputManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Base64
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.powerremapper/accessibility"
    private val TAG = "MainActivity"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Log.i(TAG, "Flutter engine configured with channel: $CHANNEL")

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        HardwareKeyBus.listener = { json ->
            mainHandler.post {
                runCatching { channel.invokeMethod("onHardwareKeyEvent", json) }
            }
        }
        channel.setMethodCallHandler { call, result ->
            Log.i(TAG, "MethodChannel call received: ${call.method}")
            try {
                when (call.method) {
                    "isServiceEnabled" -> {
                        val enabled = isAccessibilityServiceEnabled()
                        result.success(enabled)
                    }
                    "openAccessibilitySettings" -> {
                        openAccessibilitySettings()
                        result.success(null)
                    }
                    "checkAllPermissions" -> {
                        val status = checkAllPermissions()
                        result.success(status)
                    }
                    "openAppSettings" -> {
                        openAppSettings()
                        result.success(null)
                    }
                    "openOverlaySettings" -> {
                        openOverlaySettings()
                        result.success(null)
                    }
                    "openBatteryOptimizationSettings" -> {
                        openBatteryOptimizationSettings()
                        result.success(null)
                    }
                    "openNotificationPolicySettings" -> {
                        openNotificationPolicySettings()
                        result.success(null)
                    }
                    "openNotificationAccessSettings" -> {
                        openNotificationAccessSettings()
                        result.success(null)
                    }
                    "openAssistantSettings" -> {
                        openAssistantSettings()
                        result.success(null)
                    }
                    "openSystemSettings" -> {
                        startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    "getDebugStatus" -> {
                        val debug = getDebugStatus()
                        result.success(debug)
                    }
                    "getShortcuts" -> {
                        val list = ShortcutStore.getShortcuts(this)
                        result.success(
                            JSONObject().apply {
                                put("shortcuts", JSONArray(list.map { it.toJson() }))
                            }.toString()
                        )
                    }
                    "saveShortcut" -> {
                        val args = call.arguments as? Map<*, *>
                        val map = args?.get("shortcut") as? Map<*, *>
                        val cfg = ShortcutConfig.fromJson(JSONObject(map ?: emptyMap<Any, Any>()))
                        if (cfg == null) {
                            result.error("INVALID_SHORTCUT", "Missing id, mode, keys or action", null)
                        } else {
                            val list = ShortcutStore.getShortcuts(this).toMutableList()
                            val idx = list.indexOfFirst { it.id == cfg.id }
                            if (idx >= 0) list[idx] = cfg else list.add(cfg)
                            val json = ShortcutStore.saveShortcuts(this, list)
                            Log.i(TAG, "Saved shortcut: ${cfg.name} (${cfg.mode} ${cfg.keys}) -> ${cfg.action}")
                            result.success(json)
                        }
                    }
                    "deleteShortcut" -> {
                        val id = (call.arguments as? Map<*, *>)?.get("id") as? String
                        val list = ShortcutStore.getShortcuts(this).filterNot { it.id == id }
                        result.success(ShortcutStore.saveShortcuts(this, list))
                    }
                    "setShortcutEnabled" -> {
                        val args = call.arguments as? Map<*, *>
                        val id = args?.get("id") as? String
                        val enabled = args?.get("enabled") as? Boolean ?: true
                        val list = ShortcutStore.getShortcuts(this).map {
                            if (it.id == id) it.copy(enabled = enabled) else it
                        }
                        result.success(ShortcutStore.saveShortcuts(this, list))
                    }
                    "setPaused" -> {
                        val args = call.arguments as? Map<*, *>
                        val paused = args?.get("paused") as? Boolean ?: false
                        ShortcutStore.setPaused(this, paused)
                        Log.i(TAG, "Listening paused: $paused")
                        result.success(null)
                    }
                    "getPaused" -> {
                        result.success(ShortcutStore.isPaused(this))
                    }
                    "setHardwareRecording" -> {
                        val args = call.arguments as? Map<*, *>
                        val enabled = args?.get("enabled") as? Boolean ?: false
                        getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
                            .edit()
                            .putBoolean("hardware_recording", enabled)
                            .commit()
                        Log.i(TAG, "Hardware recording: $enabled")
                        result.success(null)
                    }
                    "setVibrateOnTrigger" -> {
                        val enabled = (call.arguments as? Map<*, *>)?.get("enabled") as? Boolean ?: false
                        getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
                            .edit()
                            .putBoolean(ActionExecutor.KEY_VIBRATE_ON_TRIGGER, enabled)
                            .commit()
                        result.success(null)
                    }
                    "getVibrateOnTrigger" -> {
                        result.success(
                            getSharedPreferences(ShortcutStore.PREFS, Context.MODE_PRIVATE)
                                .getBoolean(ActionExecutor.KEY_VIBRATE_ON_TRIGGER, false)
                        )
                    }
                    "getActionCatalog" -> {
                        result.success(
                            org.json.JSONObject().apply {
                                put("groups", org.json.JSONArray(ActionCatalog.GROUPS))
                                put("actions", org.json.JSONArray(ActionCatalog.ACTIONS.map { a ->
                                    org.json.JSONObject().apply {
                                        put("id", a.id)
                                        put("label", a.label)
                                        put("group", a.group)
                                        if (a.paramHint != null) put("paramHint", a.paramHint)
                                    }
                                }))
                            }.toString()
                        )
                    }
                    "testShortcut" -> {
                        val args = call.arguments as? Map<*, *>
                        val map = args?.get("shortcut") as? Map<*, *>
                        val cfg = ShortcutConfig.fromJson(JSONObject(map ?: emptyMap<Any, Any>()))
                        if (cfg == null) {
                            result.error("INVALID_SHORTCUT", "Missing fields", null)
                        } else {
                            result.success(ActionExecutor.execute(this, cfg, "Test from app"))
                        }
                    }
                    "getCtsStatus" -> {
                        result.success(getCtsStatus())
                    }
                    "getInstalledApps" -> {
                        executor.execute {
                            try {
                                val apps = loadInstalledApps()
                                mainHandler.post {
                                    result.success(apps)
                                }
                            } catch (e: Exception) {
                                Log.e(TAG, "Error fetching installed apps", e)
                                mainHandler.post {
                                    result.error("APP_LIST_ERROR", e.localizedMessage, null)
                                }
                            }
                        }
                    }
                    "getInputDevices" -> {
                        result.success(getInputDevices())
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Exception handling ${call.method}", e)
                result.error("EXCEPTION", e.localizedMessage, null)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // Let the accessibility service reuse this visible activity for
        // ringer/volume actions instead of launching a second activity
        // (which causes a screen flash).
        ActionExecutor.currentActivity = this
    }

    override fun onPause() {
        super.onPause()
        ActionExecutor.currentActivity = null
    }

    override fun onDestroy() {
        HardwareKeyBus.listener = null
        super.onDestroy()
    }

    private fun checkAllPermissions(): Map<String, Boolean> {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val isBatteryIgnored = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && pm != null) {
            pm.isIgnoringBatteryOptimizations(packageName)
        } else {
            true
        }

        val canOverlay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }

        val isAccessibility = isAccessibilityServiceEnabled()
        val hasDndAccess = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                ?.isNotificationPolicyAccessGranted == true
        } else {
            true
        }

        val hasNotificationAccess = Settings.Secure.getString(
            contentResolver, "enabled_notification_listeners"
        )?.contains(packageName) == true

        return mapOf(
            "accessibility" to isAccessibility,
            "overlay" to canOverlay,
            "batteryOptimization" to isBatteryIgnored,
            "dndAccess" to hasDndAccess,
            "notificationAccess" to hasNotificationAccess
        )
    }

    private fun getDebugStatus(): Map<String, Any?> {
        val prefs = getSharedPreferences("power_remapper_debug", Context.MODE_PRIVATE)
        return mapOf(
            "lastEventPkg" to (prefs.getString("last_event_pkg", "None") ?: "None"),
            "lastEventClass" to (prefs.getString("last_event_class", "None") ?: "None"),
            "lastEventText" to (prefs.getString("last_event_text", "None") ?: "None"),
            "lastEventTime" to (prefs.getString("last_event_time", "None") ?: "None"),
            "triggerCount" to prefs.getInt("trigger_count", 0),
            "lastActionStatus" to (prefs.getString("last_action_status", "None") ?: "None"),
            "lastWindowPkg" to (prefs.getString("last_window_pkg", "None") ?: "None"),
            "lastWindowClass" to (prefs.getString("last_window_class", "None") ?: "None"),
            "lastWindowText" to (prefs.getString("last_window_text", "") ?: ""),
            "lastWindowTime" to (prefs.getString("last_window_time", "None") ?: "None"),
            "windowLog" to (prefs.getString("window_log", "None") ?: "None")
        )
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val expected = ComponentName(this, PowerButtonAccessibilityService::class.java)
        val expectedFlat = expected.flattenToString()
        val enabledServices = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        // The setting stores colon-separated component names, but be
        // liberal about the separator so OEM quirks don't break the check.
        return enabledServices.contains(expectedFlat) ||
            (enabledServices.contains(packageName) &&
                enabledServices.contains(PowerButtonAccessibilityService::class.java.name))
    }

    /** Names of currently connected input devices (Bluetooth keyboards, gamepads, mice…). */
    private fun getInputDevices(): List<String> {
        return try {
            val inputManager = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputManager
            if (inputManager == null) return emptyList()
            val devices = mutableListOf<String>()
            val ids = inputManager.inputDeviceIds
            for (id in ids) {
                val device = inputManager.getInputDevice(id)
                device?.name?.let { name ->
                    if (name.isNotBlank()) devices.add(name)
                }
            }
            devices
        } catch (e: Exception) {
            Log.e(TAG, "Failed to list input devices", e)
            emptyList()
        }
    }

    private fun openAccessibilitySettings() {
        try {
            val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to open accessibility settings", e)
        }
    }

    private fun openAppSettings() {
        try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", packageName, null)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to open app settings", e)
        }
    }

    private fun openOverlaySettings() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to open overlay settings", e)
        }
    }

    private fun openBatteryOptimizationSettings() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            }
        } catch (e: Exception) {
            try {
                val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (ex: Exception) {
                Log.e(TAG, "Failed to open battery optimization settings", ex)
            }
        }
    }

    private fun openNotificationPolicySettings() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to open Do Not Disturb access settings", e)
        }
    }

    private fun openNotificationAccessSettings() {
        try {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to open notification access settings", e)
        }
    }

    private fun openAssistantSettings() {
        try {
            val intent = Intent(Settings.ACTION_VOICE_INPUT_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (e: Exception) {
            try {
                val intent = Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (ex: Exception) {
                Log.e(TAG, "Failed to open assistant settings", ex)
            }
        }
    }

    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            packageManager.getPackageInfo(pkg, 0)
            true
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }

    /**
     * Circle-to-Search prerequisites, shown in the app's diagnostics:
     *  - mictsInstalled: MiCTS bridge app present (primary CTS path)
     *  - googleAppInstalled: Google app present
     *  - googleDefaultAssistant: Google is the default Digital Assistant
     *    (required by MiCTS/direct VIS trigger)
     *  - ourDefaultAssistant: this app is the default assistant
     *    (long-press Home/Power path)
     */
    private fun getCtsStatus(): Map<String, Boolean> {
        // Settings.Secure.ASSISTANT / VOICE_INTERACTION_SERVICE are hidden
        // API constants, so use their literal key names.
        val assistant = Settings.Secure.getString(
            contentResolver, "assistant"
        ) ?: ""
        val voiceInteraction = Settings.Secure.getString(
            contentResolver, "voice_interaction_service"
        ) ?: ""
        val googlePkg = CircleToSearchTrigger.GOOGLE_PACKAGE
        val isGoogleDefault = assistant.contains(googlePkg) ||
            voiceInteraction.contains(googlePkg)
        val isOursDefault = assistant.contains(packageName) ||
            voiceInteraction.contains(packageName)
        return mapOf(
            "mictsInstalled" to isPackageInstalled(CircleToSearchTrigger.MICTS_PACKAGE),
            "googleAppInstalled" to isPackageInstalled(googlePkg),
            "googleDefaultAssistant" to isGoogleDefault,
            "ourDefaultAssistant" to isOursDefault
        )
    }

    private fun loadInstalledApps(): List<Map<String, String>> {
        val pm = packageManager
        val mainIntent = Intent(Intent.ACTION_MAIN, null).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val resolveInfos = pm.queryIntentActivities(mainIntent, 0)
        val result = mutableListOf<Map<String, String>>()

        for (resolveInfo in resolveInfos) {
            val pkg = resolveInfo.activityInfo.packageName
            if (pkg == packageName) continue

            val appLabel = resolveInfo.loadLabel(pm).toString()
            val iconDrawable = resolveInfo.loadIcon(pm)
            val iconBase64 = drawableToBase64(iconDrawable)

            result.add(
                mapOf(
                    "packageName" to pkg,
                    "appName" to appLabel,
                    "iconBase64" to iconBase64
                )
            )
        }

        result.sortBy { it["appName"]?.lowercase() ?: "" }
        Log.i(TAG, "Loaded ${result.size} installed apps")
        return result
    }

    private fun drawableToBase64(drawable: Drawable): String {
        return try {
            val width = if (drawable.intrinsicWidth in 1..256) drawable.intrinsicWidth else 96
            val height = if (drawable.intrinsicHeight in 1..256) drawable.intrinsicHeight else 96
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            val baos = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 85, baos)
            Base64.encodeToString(baos.toByteArray(), Base64.NO_WRAP)
        } catch (e: Exception) {
            Log.e(TAG, "Icon conversion error", e)
            ""
        }
    }
}
