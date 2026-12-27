package com.batman.device_telemetry

import android.annotation.SuppressLint
import android.app.Activity
import android.app.NotificationManager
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
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.telephony.CellInfoCdma
import android.telephony.CellInfoGsm
import android.telephony.CellInfoLte
import android.telephony.CellInfoNr
import android.telephony.CellInfoTdscdma
import android.telephony.CellInfoWcdma
import android.telephony.ServiceState
import android.telephony.TelephonyManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class DeviceTelemetryPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {
    private val channelName = "com.batman.notify_sync/device"
    private val ringtoneRequestCode = 9417
    private lateinit var channel: MethodChannel
    private lateinit var applicationContext: Context
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingRingtoneResult: MethodChannel.Result? = null
    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var ringPlayer: MediaPlayer? = null
    private var ringVibrator: Vibrator? = null
    private var savedAlarmVolume: Int? = null
    private var stopRingRunnable: Runnable? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, channelName)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stopFindMyDeviceRing()
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        pendingRingtoneResult?.success(null)
        pendingRingtoneResult = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != ringtoneRequestCode) return false
        val pending = pendingRingtoneResult ?: return true
        pendingRingtoneResult = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            pending.success(null)
            return true
        }

        val pickedUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        }

        if (pickedUri == null) {
            pending.success(mapOf("uri" to null, "title" to "Default Alarm"))
            return true
        }

        val title = try {
            RingtoneManager.getRingtone(applicationContext, pickedUri)
                ?.getTitle(applicationContext)
                ?.takeIf { it.isNotBlank() }
                ?: "Custom Tone"
        } catch (_: Throwable) {
            "Custom Tone"
        }

        pending.success(mapOf("uri" to pickedUri.toString(), "title" to title))
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getDeviceTelemetry" -> {
                executor.execute {
                    val telemetry = collectDeviceTelemetry()
                    mainHandler.post { result.success(telemetry) }
                }
            }

            "getInstalledApps" -> {
                val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                executor.execute {
                    val apps = fetchInstalledApps(includeSystem)
                    mainHandler.post { result.success(apps) }
                }
            }

            "getAppName" -> {
                val packageName = call.argument<String>("packageName")
                if (packageName.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                executor.execute {
                    val label = fetchAppName(packageName)
                    mainHandler.post { result.success(label) }
                }
            }

            "getAppIcon" -> {
                val packageName = call.argument<String>("packageName")
                if (packageName.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                executor.execute {
                    val bytes = fetchAppIconPng(packageName)
                    mainHandler.post { result.success(bytes) }
                }
            }

            "openOemBatterySettings" -> {
                result.success(openOemBatterySettings())
            }

            "openNotificationListenerSettings" -> {
                result.success(openNotificationListenerSettings())
            }

            "isNotificationListenerEnabled" -> {
                result.success(isNotificationListenerEnabled())
            }

            "isLocationServiceEnabled" -> {
                result.success(isLocationServiceEnabled())
            }

            "startFindMyDeviceRing" -> {
                val ringtoneUri = call.argument<String>("ringtoneUri")
                mainHandler.post { result.success(startFindMyDeviceRing(ringtoneUri)) }
            }

            "stopFindMyDeviceRing" -> {
                mainHandler.post { result.success(stopFindMyDeviceRing()) }
            }

            "pickRingtone" -> {
                val currentUri = call.argument<String>("currentUri")
                openRingtonePicker(currentUri, result)
            }

            "openUrl" -> {
                val url = call.argument<String>("url")
                result.success(openExternalUrl(url))
            }

            else -> result.notImplemented()
        }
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

        // 1. Battery (works on API 26–36 in both Activity & headless background isolate)
        try {
            val batteryStatus =
                applicationContext.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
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
            }
            if (batteryLevel < 0) {
                val bm =
                    applicationContext.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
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

        // 2. Network (check activeNetwork AND allNetworks fallback)
        try {
            val cm =
                applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            if (cm != null) {
                val active = cm.activeNetwork
                val activeCaps = if (active != null) cm.getNetworkCapabilities(active) else null
                if (activeCaps != null) {
                    if (activeCaps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                        wifiConnected = true
                    }
                    if (activeCaps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) {
                        mobileDataConnected = true
                    }
                }
                if (!wifiConnected || !mobileDataConnected) {
                    @Suppress("DEPRECATION")
                    val allNets = cm.allNetworks
                    for (net in allNets) {
                        val caps = cm.getNetworkCapabilities(net) ?: continue
                        val validatedOrConnected =
                            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                        if (!validatedOrConnected) continue
                        if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                            wifiConnected = true
                        }
                        if (caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) {
                            mobileDataConnected = true
                        }
                    }
                }
            }
        } catch (_: Throwable) {
        }

        if (wifiConnected) {
            // Prefer NetworkCapabilities.transportInfo (WifiInfo) on API 31+
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                try {
                    val cm =
                        applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                    if (cm != null) {
                        val activeCaps = cm.activeNetwork?.let { cm.getNetworkCapabilities(it) }
                        val activeWifiInfo = activeCaps?.transportInfo as? WifiInfo
                        wifiSsid = sanitizeSsid(activeWifiInfo?.ssid)

                        if (wifiSsid == null) {
                            @Suppress("DEPRECATION")
                            for (net in cm.allNetworks) {
                                val caps = cm.getNetworkCapabilities(net) ?: continue
                                if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue
                                val info = caps.transportInfo as? WifiInfo
                                val candidate = sanitizeSsid(info?.ssid)
                                if (candidate != null) {
                                    wifiSsid = candidate
                                    break
                                }
                            }
                        }
                    }
                } catch (_: Throwable) {
                }
            }

            // Fallback to WifiManager.connectionInfo (Android 9–11 & OEM compatibility)
            if (wifiSsid == null) {
                try {
                    val wm =
                        applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                    @Suppress("DEPRECATION")
                    wifiSsid = sanitizeSsid(wm?.connectionInfo?.ssid)
                } catch (_: Throwable) {
                    wifiSsid = null
                }
            }
        }

        // 3. Cellular / SIM / Signal bars (API 26–36 + Samsung S10 / Huawei EMUI 9.1 safe)
        try {
            val tm =
                applicationContext.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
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

                // Fallback: scan allCellInfo when signalStrength?.level is unavailable
                if (signalLevel < 0) {
                    try {
                        val cells = tm.allCellInfo
                        if (cells != null) {
                            for (cell in cells) {
                                if (!cell.isRegistered) continue
                                val lvl = extractCellLevel(cell)
                                if (lvl in 0..4) {
                                    signalLevel = lvl
                                    break
                                }
                            }
                            if (signalLevel < 0) {
                                for (cell in cells) {
                                    val lvl = extractCellLevel(cell)
                                    if (lvl in 0..4) {
                                        signalLevel = lvl
                                        break
                                    }
                                }
                            }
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

        // 4. Ringer Mode + Do Not Disturb check (accurate on Samsung & Huawei)
        try {
            val am = applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ringerMode = when (am?.ringerMode) {
                AudioManager.RINGER_MODE_SILENT -> "silent"
                AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
                AudioManager.RINGER_MODE_NORMAL -> "normal"
                else -> "normal"
            }

            if (ringerMode == "normal") {
                val nm =
                    applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                val filter = nm?.currentInterruptionFilter
                if (filter == NotificationManager.INTERRUPTION_FILTER_NONE ||
                    filter == NotificationManager.INTERRUPTION_FILTER_ALARMS ||
                    filter == NotificationManager.INTERRUPTION_FILTER_PRIORITY
                ) {
                    ringerMode = "silent"
                }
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

        val androidVersion =
            "Android ${Build.VERSION.RELEASE ?: ""} (API ${Build.VERSION.SDK_INT})".trim()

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

    private fun extractCellLevel(cell: Any): Int {
        return try {
            when (cell) {
                is CellInfoLte -> cell.cellSignalStrength.level
                is CellInfoGsm -> cell.cellSignalStrength.level
                is CellInfoWcdma -> cell.cellSignalStrength.level
                is CellInfoCdma -> cell.cellSignalStrength.level
                else -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        when (cell) {
                            is CellInfoNr -> cell.cellSignalStrength.level
                            is CellInfoTdscdma -> cell.cellSignalStrength.level
                            else -> -1
                        }
                    } else {
                        -1
                    }
                }
            }
        } catch (_: Throwable) {
            -1
        }
    }

    private fun fetchInstalledApps(includeSystem: Boolean): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        val seen = mutableSetOf<String>()
        try {
            val pm = applicationContext.packageManager
            val selfPackage = applicationContext.packageName
            val launcherIntent = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
            val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.queryIntentActivities(
                    launcherIntent,
                    PackageManager.ResolveInfoFlags.of(0L)
                )
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(launcherIntent, 0)
            }

            for (ri in resolveInfos) {
                val appInfo = ri.activityInfo?.applicationInfo ?: continue
                val pkg = appInfo.packageName ?: continue
                if (pkg == selfPackage || !seen.add(pkg)) continue

                val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
                val isUpdatedSystem =
                    (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0

                if (!includeSystem && isSystem && !isUpdatedSystem) continue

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

    private fun fetchAppName(targetPackage: String): String? {
        return try {
            val pm = applicationContext.packageManager
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getApplicationInfo(
                    targetPackage,
                    PackageManager.ApplicationInfoFlags.of(0L)
                )
            } else {
                @Suppress("DEPRECATION")
                pm.getApplicationInfo(targetPackage, 0)
            }
            pm.getApplicationLabel(appInfo).toString().takeIf { it.isNotBlank() }
        } catch (_: Throwable) {
            null
        }
    }

    private fun fetchAppIconPng(targetPackage: String): ByteArray? {
        return try {
            val drawable = applicationContext.packageManager.getApplicationIcon(targetPackage)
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
        val pm = applicationContext.packageManager
        val selfPackage = applicationContext.packageName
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
        } else if (manufacturer.contains("xiaomi") ||
            manufacturer.contains("redmi") ||
            manufacturer.contains("poco")
        ) {
            candidates.add(
                Intent().setComponent(
                    ComponentName(
                        "com.miui.securitycenter",
                        "com.miui.permcenter.autostart.AutoStartManagementActivity"
                    )
                )
            )
        }

        candidates.add(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        candidates.add(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$selfPackage")
            }
        )

        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (intent.resolveActivity(pm) != null) {
                    applicationContext.startActivity(intent)
                    return true
                }
            } catch (_: Throwable) {
                continue
            }
        }
        return false
    }

    private fun openNotificationListenerSettings(): Boolean {
        val selfPackage = applicationContext.packageName
        return try {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            applicationContext.startActivity(intent)
            true
        } catch (_: Throwable) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$selfPackage")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                applicationContext.startActivity(fallback)
                true
            } catch (_: Throwable) {
                false
            }
        }
    }

    private fun sanitizeSsid(rawSsid: String?): String? {
        if (rawSsid.isNullOrBlank()) return null
        val cleaned = rawSsid.trim().trim('"').trim()
        if (cleaned.isEmpty()) return null
        if (cleaned.equals("<unknown ssid>", ignoreCase = true)) return null
        if (cleaned.equals("0x", ignoreCase = true)) return null
        return cleaned
    }

    private fun openRingtonePicker(currentUri: String?, result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (activity == null) {
            result.success(null)
            return
        }
        pendingRingtoneResult?.success(null)
        pendingRingtoneResult = result
        try {
            val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALL)
                putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Select Find My Device Ringtone")
                putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                putExtra(
                    RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI,
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                )
                if (!currentUri.isNullOrBlank()) {
                    putExtra(
                        RingtoneManager.EXTRA_RINGTONE_EXISTING_URI,
                        Uri.parse(currentUri)
                    )
                }
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, ringtoneRequestCode)
        } catch (_: Throwable) {
            pendingRingtoneResult = null
            result.success(null)
        }
    }

    private fun openExternalUrl(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        return try {
            val parsed = Uri.parse(url.trim())
            if (parsed.scheme != "https" && parsed.scheme != "http") return false
            val intent = Intent(Intent.ACTION_VIEW, parsed).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            applicationContext.startActivity(intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun startFindMyDeviceRing(customRingtoneUri: String? = null): Boolean {
        return try {
            stopFindMyDeviceRing()

            val am = applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            if (am != null) {
                val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                if (maxVol > 0) {
                    savedAlarmVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
                    val targetVol = (maxVol * 0.85).toInt().coerceAtLeast(1)
                    am.setStreamVolume(AudioManager.STREAM_ALARM, targetVol, 0)
                }
            }

            val candidates = mutableListOf<Uri>()
            if (!customRingtoneUri.isNullOrBlank()) {
                try {
                    candidates.add(Uri.parse(customRingtoneUri.trim()))
                } catch (_: Throwable) {
                }
            }
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)?.let { candidates.add(it) }
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)?.let { candidates.add(it) }
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)?.let { candidates.add(it) }

            val audioAttrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            for (uri in candidates) {
                var player: MediaPlayer? = null
                try {
                    player = MediaPlayer()
                    ringPlayer = player
                    player.setAudioAttributes(audioAttrs)
                    player.setDataSource(applicationContext, uri)
                    player.isLooping = true
                    player.prepare()
                    player.start()
                    break
                } catch (_: Throwable) {
                    ringPlayer = null
                    try {
                        player?.release()
                    } catch (_: Throwable) {
                    }
                }
            }

            // Gentle repeating vibration pattern (API 26+ safe)
            try {
                val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = applicationContext.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vm?.defaultVibrator
                } else {
                    @Suppress("DEPRECATION")
                    applicationContext.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }
                if (vibrator != null && vibrator.hasVibrator()) {
                    val pattern = longArrayOf(0, 500, 400, 500, 800)
                    vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
                    ringVibrator = vibrator
                }
            } catch (_: Throwable) {
            }

            val runnable = Runnable { stopFindMyDeviceRing() }
            stopRingRunnable = runnable
            mainHandler.postDelayed(runnable, 30_000L)
            true
        } catch (_: Throwable) {
            stopFindMyDeviceRing()
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopFindMyDeviceRing(): Boolean {
        try {
            stopRingRunnable?.let { mainHandler.removeCallbacks(it) }
            stopRingRunnable = null
        } catch (_: Throwable) {
        }

        val playerToRelease = ringPlayer
        ringPlayer = null
        if (playerToRelease != null) {
            try {
                if (playerToRelease.isPlaying) playerToRelease.stop()
            } catch (_: Throwable) {
            } finally {
                try {
                    playerToRelease.release()
                } catch (_: Throwable) {
                }
            }
        }

        try {
            ringVibrator?.cancel()
        } catch (_: Throwable) {
        } finally {
            ringVibrator = null
        }

        val prevVol = savedAlarmVolume
        if (prevVol != null) {
            try {
                val am = applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                am?.setStreamVolume(AudioManager.STREAM_ALARM, prevVol, 0)
            } catch (_: Throwable) {
            } finally {
                savedAlarmVolume = null
            }
        }
        return true
    }

    private fun isLocationServiceEnabled(): Boolean {
        return try {
            val lm = applicationContext.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                ?: return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                lm.isLocationEnabled
            } else {
                @Suppress("DEPRECATION")
                val mode = Settings.Secure.getInt(
                    applicationContext.contentResolver,
                    Settings.Secure.LOCATION_MODE,
                    Settings.Secure.LOCATION_MODE_OFF
                )
                mode != Settings.Secure.LOCATION_MODE_OFF
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        return try {
            val selfPackage = applicationContext.packageName
            val flat = Settings.Secure.getString(
                applicationContext.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            flat.split(":").any { entry ->
                val component = ComponentName.unflattenFromString(entry)
                component?.packageName == selfPackage
            }
        } catch (_: Throwable) {
            false
        }
    }
}
