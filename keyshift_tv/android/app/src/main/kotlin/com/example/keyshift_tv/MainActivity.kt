package com.example.keyshift_tv

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.net.Uri
import android.provider.Settings
import android.text.TextUtils
import android.util.Base64
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "MainActivity"
        private const val CHANNEL = "com.example.keyshift_tv/control"
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getStatus" -> result.success(getStatus())

                    "getMappings" -> {
                        val json = TvMappingStore.toJson(
                            TvMappingStore.getMappings(this)
                        ).toString()
                        result.success(json)
                    }

                    "saveMappings" -> {
                        val raw = call.arguments as? String ?: "{}"
                        val saved = TvMappingStore.saveMappingsFromJson(this, raw)
                        Log.i(TAG, "Saved ${saved.size} mappings")
                        result.success(saved.size)
                    }

                    "setPaused" -> {
                        val paused = call.arguments as? Boolean ?: false
                        TvMappingStore.setPaused(this, paused)
                        Log.i(TAG, "Listening paused: $paused")
                        result.success(null)
                    }

                    "openAccessibilitySettings" -> {
                        openAccessibilitySettings()
                        result.success(null)
                    }

                    "openBatteryOptimizationSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("BATTERY_SETTINGS", e.message, null)
                        }
                    }

                    "setKeyCapture" -> {
                        val active = call.arguments as? Boolean ?: false
                        TvKeyCaptureState.active = active
                        result.success(null)
                    }

                    "getInstalledApps" -> {
                        executor.execute {
                            try {
                                val apps = loadInstalledApps()
                                mainHandler.post { result.success(apps) }
                            } catch (e: Exception) {
                                Log.e(TAG, "Error fetching installed apps", e)
                                mainHandler.post {
                                    result.error("APP_LIST_ERROR", e.localizedMessage, null)
                                }
                            }
                        }
                    }

                    "testAction" -> {
                        val args = call.arguments as? Map<*, *>
                        val action = args?.get("action") as? String ?: ""
                        val param = args?.get("param") as? String
                        val paramLabel = args?.get("paramLabel") as? String
                        val probe = TvMapping(
                            id = "test",
                            keyCode = -1,
                            keyLabel = "Test",
                            trigger = TvTriggers.PRESS,
                            action = action,
                            param = param,
                            paramLabel = paramLabel,
                        )
                        result.success(TvActionExecutor.execute(this, probe, "Test from app"))
                    }

                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Exception handling ${call.method}", e)
                result.error("EXCEPTION", e.localizedMessage, null)
            }
        }

        // Remote buttons captured by the accessibility service are forwarded
        // to Flutter through this channel.
        TvKeyEvents.listener = { data ->
            runOnUiThread { channel?.invokeMethod("onKeyCaptured", data) }
        }
    }

    override fun onResume() {
        super.onResume()
        KeyShiftTvAppState.uiVisible = true
    }

    override fun onPause() {
        KeyShiftTvAppState.uiVisible = false
        // Never leave capture armed while another app is in front.
        TvKeyCaptureState.active = false
        super.onPause()
    }

    override fun onDestroy() {
        TvKeyEvents.listener = null
        TvKeyCaptureState.active = false
        channel?.setMethodCallHandler(null)
        channel = null
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun getStatus(): Map<String, Any> = mapOf(
        "accessibilityEnabled" to isAccessibilityServiceEnabled(),
        "serviceConnected" to TvRuntimeState.serviceConnected,
        "paused" to TvMappingStore.isPaused(this),
        "sdkInt" to Build.VERSION.SDK_INT,
        "lastKeyCode" to TvRuntimeState.lastKeyCode,
        "lastKeyName" to TvRuntimeState.lastKeyName,
        "lastKeyTime" to TvRuntimeState.lastKeyTime,
        "lastActionStatus" to TvRuntimeState.lastActionStatus,
        "lastActionTime" to TvRuntimeState.lastActionTime,
        "triggerCount" to TvRuntimeState.triggerCount,
        "recentKeys" to TvRuntimeState.recentKeys,
        "batteryIgnored" to isBatteryIgnored(),
    )

    private fun isBatteryIgnored(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return true
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val expected = ComponentName(this, TvAccessibilityService::class.java)
        val enabledServices = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        val splitter = TextUtils.SimpleStringSplitter(':')
        splitter.setString(enabledServices)
        while (splitter.hasNext()) {
            val entry = splitter.next()
            val component = ComponentName.unflattenFromString(entry)
            if (component != null && component == expected) return true
            if (entry.contains(packageName) && entry.contains("TvAccessibilityService")) return true
        }
        return false
    }

    private fun openAccessibilitySettings() {
        try {
            startActivity(
                Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to open accessibility settings", e)
            try {
                startActivity(
                    Intent(Settings.ACTION_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                )
            } catch (ex: Exception) {
                Log.e(TAG, "Failed to open settings", ex)
            }
        }
    }

    private fun loadInstalledApps(): List<Map<String, String>> {
        val pm = packageManager
        val launchCategories = listOf(
            Intent.CATEGORY_LAUNCHER,
            Intent.CATEGORY_LEANBACK_LAUNCHER,
        )
        val seen = mutableSetOf<String>()
        val result = mutableListOf<Map<String, String>>()

        for (category in launchCategories) {
            val intent = Intent(Intent.ACTION_MAIN, null).apply {
                addCategory(category)
            }
            val resolveInfos = pm.queryIntentActivities(intent, 0)
            for (info in resolveInfos) {
                val pkg = info.activityInfo.packageName
                if (pkg == packageName || !seen.add(pkg)) continue
                val appLabel = info.loadLabel(pm).toString()
                val icon = drawableToBase64(info.loadIcon(pm))
                result.add(
                    mapOf(
                        "packageName" to pkg,
                        "appName" to appLabel,
                        "iconBase64" to icon,
                    )
                )
            }
        }
        result.sortBy { it["appName"]?.lowercase() ?: "" }
        Log.i(TAG, "Loaded ${result.size} launchable apps")
        return result
    }

    private fun drawableToBase64(drawable: Drawable): String {
        return try {
            val size = 96
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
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
