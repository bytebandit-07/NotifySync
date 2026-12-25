package com.batman.notify_sync

import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.provider.Settings
import android.telephony.ServiceState
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.batman.notify_sync/device"
    private val executor = Executors.newCachedThreadPool()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDeviceTelemetry" -> {
                        executor.execute {
                            val telemetry = collectDeviceTelemetry()
                            runOnUiThread { result.success(telemetry) }
                        }
                    }

                    "getInstalledApps" -> {
                        val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                        executor.execute {
                            val apps = fetchInstalledApps(includeSystem)
                            runOnUiThread { result.success(apps) }
                        }
                    }

                    "getAppIcon" -> {
                        val packageName = call.argument<String>("packageName")
                        if (packageName.isNullOrBlank()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            val bytes = fetchAppIconPng(packageName)
                            runOnUiThread { result.success(bytes) }
                        }
                    }

                    "openOemBatterySettings" -> {
                        val opened = openOemBatterySettings()
                        result.success(opened)
                    }

                    "openNotificationListenerSettings" -> {
                        val opened = openNotificationListenerSettings()
                        result.success(opened)
                    }

                    "isNotificationListenerEnabled" -> {
                        result.success(isNotificationListenerEnabled())
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }

    @SuppressLint("MissingPermission")
    private fun collectDeviceTelemetry(): Map<String, Any?> {
        var batteryLevel = -1
        var isCharging = false
        var chargingType = "none"
        var wifiConnected = false
        var wifiSsid: String? = null
        var mobileDataConnected = false
        var signalLevel = -1
        var simState = "unknown"
        var carrierName = ""
        var ringerMode = "normal"

        try {
            val batteryStatus = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            if (batteryStatus != null) {
                val level = batteryStatus.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                val scale = batteryStatus.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
                if (level >= 0 && scale > 0) {
                    batteryLevel = ((level * 100f) / scale).toInt().coerceIn(0, 100)
                }

                val status = batteryStatus.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
                isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                    status == BatteryManager.BATTERY_STATUS_FULL

                val chargePlug = batteryStatus.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1)
                chargingType = when (chargePlug) {
                    BatteryManager.BATTERY_PLUGGED_AC -> "ac"
                    BatteryManager.BATTERY_PLUGGED_USB -> "usb"
                    BatteryManager.BATTERY_PLUGGED_WIRELESS -> "wireless"
                    else -> if (isCharging) "ac" else "none"
                }
            } else {
                val bm = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
                if (bm != null) {
                    val cap = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                    if (cap in 0..100) batteryLevel = cap
                    isCharging = bm.isCharging
                    chargingType = if (isCharging) "ac" else "none"
                }
            }
        } catch (_: Throwable) {
            // Keep defaults safely across OEM ROMs.
        }

        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            if (cm != null) {
                val network = cm.activeNetwork
                val caps = if (network != null) cm.getNetworkCapabilities(network) else null
                if (caps != null) {
                    wifiConnected = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
                    mobileDataConnected = caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)
                }
            }
        } catch (_: Throwable) {
        }

        if (wifiConnected) {
            try {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                @Suppress("DEPRECATION")
                val info = wm?.connectionInfo
                val rawSsid = info?.ssid
                if (!rawSsid.isNullOrBlank() && rawSsid != "<unknown ssid>") {
                    wifiSsid = rawSsid.trim('"')
                }
            } catch (_: Throwable) {
                wifiSsid = null
            }
        }

        try {
            val tm = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            if (tm != null) {
                carrierName = tm.networkOperatorName?.trim().orEmpty()
                if (carrierName.isEmpty()) {
                    carrierName = tm.simOperatorName?.trim().orEmpty()
                }

                simState = when (tm.simState) {
                    TelephonyManager.SIM_STATE_ABSENT -> "absent"
                    TelephonyManager.SIM_STATE_READY -> "ready"
                    TelephonyManager.SIM_STATE_UNKNOWN -> "unknown"
                    else -> "unknown"
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    try {
                        val level = tm.signalStrength?.level
                        if (level != null && level in 0..4) {
                            signalLevel = level
                        }
                    } catch (_: Throwable) {
                    }
                }

                try {
                    val state = tm.serviceState?.state
                    if (state == ServiceState.STATE_OUT_OF_SERVICE ||
                        state == ServiceState.STATE_EMERGENCY_ONLY ||
                        state == ServiceState.STATE_POWER_OFF
                    ) {
                        if (simState != "absent") {
                            simState = "no_service"
                        }
                        if (signalLevel < 0) signalLevel = 0
                    }
                } catch (_: Throwable) {
                }

                if (simState == "absent") {
                    signalLevel = 0
                }
            }
        } catch (_: Throwable) {
        }

        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ringerMode = when (am?.ringerMode) {
                AudioManager.RINGER_MODE_SILENT -> "silent"
                AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
                AudioManager.RINGER_MODE_NORMAL -> "normal"
                else -> "normal"
            }
        } catch (_: Throwable) {
        }

        val manufacturer = Build.MANUFACTURER?.trim().orEmpty()
        val model = Build.MODEL?.trim().orEmpty()
        val deviceModel = if (model.startsWith(manufacturer, ignoreCase = true)) {
            model
        } else {
            "$manufacturer $model".trim()
        }.ifEmpty { "Android Device" }

        val androidVersion = "Android ${Build.VERSION.RELEASE ?: ""} (API ${Build.VERSION.SDK_INT})".trim()

        return mapOf(
            "batteryLevel" to batteryLevel,
            "isCharging" to isCharging,
            "chargingType" to chargingType,
            "wifiConnected" to wifiConnected,
            "wifiSsid" to wifiSsid,
            "mobileDataConnected" to mobileDataConnected,
            "signalLevel" to signalLevel,
            "simState" to simState,
            "carrierName" to carrierName,
            "ringerMode" to ringerMode,
            "deviceModel" to deviceModel,
            "androidVersion" to androidVersion,
        )
    }

    private fun fetchInstalledApps(includeSystem: Boolean): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        try {
            val pm = packageManager
            val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getInstalledApplications(PackageManager.ApplicationInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.getInstalledApplications(PackageManager.GET_META_DATA)
            }

            for (appInfo in packages) {
                val pkg = appInfo.packageName ?: continue
                if (pkg == packageName) continue

                val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
                val isUpdatedSystem = (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
                val hasLauncher = pm.getLaunchIntentForPackage(pkg) != null

                if (!includeSystem && isSystem && !isUpdatedSystem) continue
                // Skip non-launchable background system packages even when includeSystem=true
                // so the user only sees meaningful apps.
                if (includeSystem && isSystem && !hasLauncher) continue

                val label = try {
                    pm.getApplicationLabel(appInfo).toString().ifBlank { pkg }
                } catch (_: Throwable) {
                    pkg
                }

                results.add(
                    mapOf(
                        "packageName" to pkg,
                        "appName" to label,
                        "isSystemApp" to (isSystem && !isUpdatedSystem),
                    )
                )
            }

            results.sortBy { (it["appName"] as String).lowercase() }
        } catch (_: Throwable) {
        }
        return results
    }

    private fun fetchAppIconPng(targetPackage: String): ByteArray? {
        return try {
            val drawable = packageManager.getApplicationIcon(targetPackage)
            val bitmap = drawableToBitmap(drawable, 96)
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 90, stream)
            stream.toByteArray()
        } catch (_: Throwable) {
            null
        }
    }

    private fun drawableToBitmap(drawable: Drawable, size: Int): Bitmap {
        if (drawable is BitmapDrawable && drawable.bitmap != null) {
            val src = drawable.bitmap
            return if (src.width == size && src.height == size) {
                src
            } else {
                Bitmap.createScaledBitmap(src, size, size, true)
            }
        }
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, canvas.width, canvas.height)
        drawable.draw(canvas)
        return bitmap
    }

    private fun openOemBatterySettings(): Boolean {
        val manufacturer = Build.MANUFACTURER?.lowercase().orEmpty()
        val candidates = mutableListOf<Intent>()

        if (manufacturer.contains("huawei") || manufacturer.contains("honor")) {
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.huawei.systemmanager",
                        "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"
                    )
                )
            )
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.huawei.systemmanager",
                        "com.huawei.systemmanager.optimize.process.ProtectActivity"
                    )
                )
            )
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.huawei.systemmanager",
                        "com.huawei.systemmanager.appcontrol.activity.StartupAppControlActivity"
                    )
                )
            )
        } else if (manufacturer.contains("samsung")) {
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.samsung.android.lool",
                        "com.samsung.android.sm.battery.ui.BatteryActivity"
                    )
                )
            )
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.samsung.android.lool",
                        "com.samsung.android.sm.ui.battery.BatteryActivity"
                    )
                )
            )
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.samsung.android.sm_cn",
                        "com.samsung.android.sm.ui.ram.AutoRunActivity"
                    )
                )
            )
        } else if (manufacturer.contains("xiaomi") || manufacturer.contains("redmi") || manufacturer.contains("poco")) {
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.miui.securitycenter",
                        "com.miui.permcenter.autostart.AutoStartManagementActivity"
                    )
                )
            )
        }

        // Generic Android battery optimization fallback
        candidates.add(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
            }
        )
        candidates.add(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        candidates.add(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
        )

        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (intent.resolveActivity(packageManager) != null) {
                    startActivity(intent)
                    return true
                }
            } catch (_: Throwable) {
                continue
            }
        }
        return false
    }

    private fun openNotificationListenerSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Throwable) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
                true
            } catch (_: Throwable) {
                false
            }
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        return try {
            val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                ?: return false
            flat.split(":").any { entry ->
                val component = ComponentName.unflattenFromString(entry)
                component?.packageName == packageName
            }
        } catch (_: Throwable) {
            false
        }
    }
}
