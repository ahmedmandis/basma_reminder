package com.basma.reminder.basma_reminder

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.UUID
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * خدمة مراقبة أصلية (Native Kotlin) تعمل بشكل مستقل عن FlutterEngine.
 * تبقى نشطة حتى عند إغلاق التطبيق من Recents أو قفل الشاشة على هواتف سامسونج One UI.
 */
class BasmatiMonitorService : Service() {

    companion object {
        const val TAG = "BasmatiMonitorService"
        const val MONITOR_CHANNEL_ID = "basmati_monitor_min_channel"
        const val OLD_MONITOR_CHANNEL_ID = "basmati_monitor_fg_channel"
        const val MONITOR_NOTIF_ID = 7701

        const val NORMAL_CHANNEL_ID = "basma_normal_channel"
        const val ALARM_CHANNEL_ID = "basma_alarm_channel"
        const val PRIMARY_ALERT_ID = 9001
        const val REPEAT_BASE_ID = 9100

        const val ACTION_START = "com.basma.reminder.action.START_MONITOR"
        const val ACTION_STOP = "com.basma.reminder.action.STOP_MONITOR"
        const val ACTION_WATCHDOG = "com.basma.reminder.action.WATCHDOG"

        const val FLUTTER_PREFS = "FlutterSharedPreferences"
        const val NATIVE_PREFS = "BasmatiNativePrefs"
        const val KEY_LOCATIONS = "flutter.basma_work_locations_v1"
        const val KEY_RECORDS = "flutter.basma_attendance_records_v1"
        const val KEY_SETTINGS = "flutter.basma_app_settings_v1"
        const val KEY_PENDING = "flutter.basma_pending_reminder_v1"

        private val lock = Any()
        @Volatile
        var isRunning: Boolean = false

        fun shouldRun(context: Context): Boolean {
            if (!hasLocationPermission(context)) return false
            val prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            val settingsRaw = prefs.getString(KEY_SETTINGS, null)
            if (settingsRaw != null) {
                try {
                    val s = JSONObject(settingsRaw)
                    if (!s.optBoolean("isMonitoringActive", true)) return false
                    if (!s.optBoolean("highAccuracyBackgroundMode", true)) return false
                } catch (_: Exception) {}
            }
            val locsRaw = prefs.getString(KEY_LOCATIONS, null) ?: return false
            return try {
                val arr = JSONArray(locsRaw)
                (0 until arr.length()).any { arr.optJSONObject(it)?.optBoolean("isEnabled", true) == true }
            } catch (_: Exception) {
                false
            }
        }

        fun hasLocationPermission(context: Context): Boolean {
            val fine = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACCESS_FINE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
            val coarse = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
            return fine || coarse
        }

        fun startIfNeeded(context: Context) {
            if (!shouldRun(context)) {
                stop(context)
                return
            }
            val intent = Intent(context, BasmatiMonitorService::class.java).apply {
                action = ACTION_START
            }
            try {
                ContextCompat.startForegroundService(context, intent)
                scheduleWatchdog(context, 10 * 60 * 1000L)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start foreground service: $e")
                addNativeLog(context, "تعذّر بدء الخدمة الأصلية: ${e.message}")
            }
        }

        fun stop(context: Context) {
            cancelWatchdog(context)
            try {
                context.stopService(Intent(context, BasmatiMonitorService::class.java))
            } catch (_: Exception) {}
        }

        fun scheduleWatchdog(context: Context, delayMs: Long) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val pi = PendingIntent.getBroadcast(
                context,
                8801,
                Intent(context, BasmatiBootReceiver::class.java).apply { action = ACTION_WATCHDOG },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val triggerAt = SystemClock.elapsedRealtime() + delayMs
            try {
                am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
            } catch (_: Exception) {
                am.set(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
            }
        }

        fun cancelWatchdog(context: Context) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val pi = PendingIntent.getBroadcast(
                context,
                8801,
                Intent(context, BasmatiBootReceiver::class.java).apply { action = ACTION_WATCHDOG },
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            ) ?: return
            am.cancel(pi)
        }

        fun addNativeLog(context: Context, message: String) {
            synchronized(lock) {
                try {
                    val prefs = context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE)
                    val arr = try {
                        JSONArray(prefs.getString("diag_logs", "[]") ?: "[]")
                    } catch (_: Exception) {
                        JSONArray()
                    }
                    val ts = SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(Date())
                    val next = JSONArray()
                    next.put("[$ts] [خدمة أصلية] $message")
                    val maxKeep = min(arr.length(), 29)
                    for (i in 0 until maxKeep) {
                        next.put(arr.optString(i))
                    }
                    prefs.edit().putString("diag_logs", next.toString()).apply()
                } catch (_: Exception) {}
            }
        }

        fun getStatusMap(context: Context): Map<String, Any?> {
            val prefs = context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE)
            val logs = mutableListOf<String>()
            try {
                val arr = JSONArray(prefs.getString("diag_logs", "[]") ?: "[]")
                for (i in 0 until arr.length()) {
                    logs.add(arr.optString(i))
                }
            } catch (_: Exception) {}
            val lastFixAt = prefs.getLong("last_fix_at", 0L)
            val lastDist = prefs.getFloat("last_distance", -1f)
            return mapOf(
                "running" to isRunning,
                "lastFixAt" to (if (lastFixAt > 0L) lastFixAt else null),
                "lastDistance" to (if (lastDist >= 0f) lastDist.toDouble() else null),
                "lastLocationName" to prefs.getString("last_location_name", null),
                "lastProvider" to prefs.getString("last_provider", null),
                "logs" to logs,
            )
        }

        fun clearNativeLogs(context: Context) {
            context.getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE)
                .edit()
                .remove("diag_logs")
                .apply()
        }

        fun cancelNativeAlerts(context: Context) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(PRIMARY_ALERT_ID)
            for (i in 1..12) {
                nm?.cancel(REPEAT_BASE_ID + i)
            }
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            for (i in 1..12) {
                val pi = PendingIntent.getBroadcast(
                    context,
                    REPEAT_BASE_ID + i,
                    Intent(context, BasmatiAlertActionReceiver::class.java).apply {
                        action = BasmatiAlertActionReceiver.ACTION_REPEAT
                    },
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
                )
                if (pi != null) am.cancel(pi)
            }
        }

        private fun ensureAlertChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            if (nm.getNotificationChannel(NORMAL_CHANNEL_ID) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        NORMAL_CHANNEL_ID,
                        "تنبيهات البصمة العادية / Punch Reminders",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Single alert when entering or leaving work radius"
                        enableVibration(true)
                    },
                )
            }
            if (nm.getNotificationChannel(ALARM_CHANNEL_ID) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        ALARM_CHANNEL_ID,
                        "منبه البصمة المتكرر / Repeating Punch Alarm",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Repeating alarm until attendance punch is confirmed"
                        enableVibration(true)
                        vibrationPattern = longArrayOf(0, 600, 300, 600, 300, 900)
                    },
                )
            }
        }

        fun showAlertNotification(
            context: Context,
            recordId: String,
            locationId: String,
            locationName: String,
            eventType: String,
            alertMode: String,
            repeatIntervalMinutes: Int,
            isEn: Boolean,
            enableSound: Boolean,
            enableVibration: Boolean,
            repeatIndex: Int = 0,
        ) {
            ensureAlertChannels(context)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val isAlarm = alertMode == "repeatingAlarm"
            val isEnter = eventType == "enter"

            val baseTitle = if (isEn) {
                if (isEnter) "⏰ Punch In — $locationName" else "⏰ Punch Out — $locationName"
            } else {
                if (isEnter) "⏰ بصمة الحضور — $locationName" else "⏰ بصمة الانصراف — $locationName"
            }
            val title = if (repeatIndex > 0) {
                if (isEn) "$baseTitle (Reminder $repeatIndex)" else "$baseTitle (تذكير $repeatIndex)"
            } else {
                baseTitle
            }
            val prompt = if (isEn) {
                if (isEnter) "Don't forget to punch in" else "Don't forget to punch out"
            } else {
                if (isEnter) "لا تنسَ بصمة الحضور" else "لا تنسَ بصمة الانصراف"
            }
            val body = if (repeatIndex > 0) {
                if (isEn) "Still unconfirmed! $prompt and tap Confirm." else "لسه ما أكدتش البصمة! $prompt واضغط «تمت البصمة»."
            } else if (isAlarm) {
                if (isEn) "$prompt! Repeats every $repeatIntervalMinutes min until confirmed."
                else "$prompt! سيتكرر التنبيه كل $repeatIntervalMinutes د حتى تؤكد البصمة."
            } else {
                if (isEn) "$prompt before leaving your work zone." else "$prompt قبل الابتعاد عن نطاق العمل."
            }

            val openIntent = PendingIntent.getActivity(
                context,
                9010,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val confirmPi = PendingIntent.getBroadcast(
                context,
                9011,
                Intent(context, BasmatiAlertActionReceiver::class.java).apply {
                    action = BasmatiAlertActionReceiver.ACTION_CONFIRM
                    putExtra("recordId", recordId)
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val snoozePi = PendingIntent.getBroadcast(
                context,
                9012,
                Intent(context, BasmatiAlertActionReceiver::class.java).apply {
                    action = BasmatiAlertActionReceiver.ACTION_SNOOZE
                    putExtra("recordId", recordId)
                    putExtra("locationId", locationId)
                    putExtra("locationName", locationName)
                    putExtra("eventType", eventType)
                    putExtra("alertMode", alertMode)
                    putExtra("repeatIntervalMinutes", repeatIntervalMinutes)
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val channelId = if (isAlarm) ALARM_CHANNEL_ID else NORMAL_CHANNEL_ID
            val builder = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setContentIntent(openIntent)
                .setPriority(if (isAlarm) NotificationCompat.PRIORITY_MAX else NotificationCompat.PRIORITY_HIGH)
                .setCategory(if (isAlarm) NotificationCompat.CATEGORY_ALARM else NotificationCompat.CATEGORY_REMINDER)
                .setOngoing(isAlarm)
                .setAutoCancel(!isAlarm)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .addAction(0, if (isEn) "Confirm ✓" else "تمت البصمة ✓", confirmPi)
                .addAction(0, if (isEn) "Snooze 5m" else "غفوة 5 دقائق", snoozePi)

            if (isAlarm && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                builder.setFullScreenIntent(openIntent, true)
            }
            if (!enableSound) builder.setSilent(true)
            if (enableVibration) {
                builder.setVibrate(longArrayOf(0, 500, 250, 500))
            }

            val notifId = if (repeatIndex == 0) PRIMARY_ALERT_ID else REPEAT_BASE_ID + repeatIndex
            try {
                nm.notify(notifId, builder.build())
            } catch (_: Exception) {
                builder.setFullScreenIntent(null, false).setOngoing(false)
                nm.notify(notifId, builder.build())
            }
        }

        fun scheduleNativeRepeats(
            context: Context,
            recordId: String,
            locationId: String,
            locationName: String,
            eventType: String,
            alertMode: String,
            repeatIntervalMinutes: Int,
            maxRepeats: Int,
        ) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intervalMs = max(1, min(30, repeatIntervalMinutes)) * 60_000L
            val count = max(1, min(12, maxRepeats))
            for (i in 1..count) {
                val intent = Intent(context, BasmatiAlertActionReceiver::class.java).apply {
                    action = BasmatiAlertActionReceiver.ACTION_REPEAT
                    putExtra("recordId", recordId)
                    putExtra("locationId", locationId)
                    putExtra("locationName", locationName)
                    putExtra("eventType", eventType)
                    putExtra("alertMode", alertMode)
                    putExtra("repeatIntervalMinutes", repeatIntervalMinutes)
                    putExtra("repeatIndex", i)
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    REPEAT_BASE_ID + i,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                val triggerAt = System.currentTimeMillis() + intervalMs * i
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
                        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                    } else {
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                    }
                } catch (_: Exception) {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                }
            }
        }

        fun updateWidget(context: Context, pendingTitle: String?, statusText: String) {
            try {
                val wd = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
                val editor = wd.edit()
                if (pendingTitle != null) editor.putString("status", pendingTitle)
                else editor.putString("status", statusText)
                editor.apply()

                val mgr = AppWidgetManager.getInstance(context)
                val ids = mgr.getAppWidgetIds(ComponentName(context, BasmatiWidgetProvider::class.java))
                if (ids.isNotEmpty()) {
                    context.sendBroadcast(
                        Intent(context, BasmatiWidgetProvider::class.java).apply {
                            action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                            putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                        },
                    )
                }
            } catch (_: Exception) {}
        }
    }

    private lateinit var fusedClient: FusedLocationProviderClient
    private var locationManager: LocationManager? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var startedForeground = false
    private var lastWifiCheckMs = 0L

    private val fusedCallback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            val loc = result.lastLocation ?: return
            handleLocation(loc, "Fused")
        }
    }

    private val legacyListener = object : LocationListener {
        override fun onLocationChanged(location: Location) {
            handleLocation(location, location.provider ?: "GPS")
        }

        @Deprecated("Deprecated in Java")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
        override fun onProviderEnabled(provider: String) {}
        override fun onProviderDisabled(provider: String) {}
    }

    @Volatile
    private var lastNearestDistance = Double.MAX_VALUE
    @Volatile
    private var lastSmartSaver = true
    @Volatile
    private var lastFusedFixMs = 0L
    private val pendingExitAtMs = mutableMapOf<String, Long>()
    private val lastAlertAtMs = mutableMapOf<String, Long>()

    private val periodicCheckRunnable = object : Runnable {
        override fun run() {
            if (!isRunning) return
            if (!shouldRun(this@BasmatiMonitorService)) {
                addNativeLog(this@BasmatiMonitorService, "إيقاف الخدمة: المراقبة معطلة أو لا توجد مواقع")
                stopSelf()
                return
            }
            checkWifiOnly()
            // نطلب قراءة جديدة فقط إذا لم يصل تحديث تلقائي من Fused مؤخراً لتقليل التذبذب والبطارية.
            if (System.currentTimeMillis() - lastFusedFixMs > 25_000L) {
                requestSingleFusedFix()
            }
            val delayMs = if (lastSmartSaver && lastNearestDistance > 2000.0) 90_000L else 30_000L
            mainHandler.postDelayed(this, delayMs)
        }
    }

    override fun onCreate() {
        super.onCreate()
        fusedClient = LocationServices.getFusedLocationProviderClient(this)
        locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        createMonitorChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP || !shouldRun(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        promoteForeground("بصمتي", "نشط بالخلفية")

        if (!isRunning) {
            isRunning = true
            startLocationUpdates()
            mainHandler.removeCallbacks(periodicCheckRunnable)
            mainHandler.postDelayed(periodicCheckRunnable, 30_000L)
            addNativeLog(this, "بدأت الخدمة الأصلية في الخلفية بنجاح ✓")
        } else {
            requestSingleFusedFix()
        }

        scheduleWatchdog(this, 10 * 60 * 1000L)
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        if (shouldRun(this)) {
            addNativeLog(this, "إغلاق الواجهة من Recents — جدولة إعادة تشغيل فورية للخدمة")
            scheduleWatchdog(this, 2_000L)
        }
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        isRunning = false
        mainHandler.removeCallbacks(periodicCheckRunnable)
        try {
            fusedClient.removeLocationUpdates(fusedCallback)
        } catch (_: Exception) {}
        try {
            locationManager?.removeUpdates(legacyListener)
        } catch (_: Exception) {}
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createMonitorChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        try {
            nm.deleteNotificationChannel(OLD_MONITOR_CHANNEL_ID)
        } catch (_: Exception) {}
        if (nm.getNotificationChannel(MONITOR_CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    MONITOR_CHANNEL_ID,
                    "مراقبة بصمتي (مخفي صامت)",
                    NotificationManager.IMPORTANCE_MIN,
                ).apply {
                    description = "Hidden minimal status inside notification shade only"
                    setShowBadge(false)
                    enableVibration(false)
                    setSound(null, null)
                    lockscreenVisibility = Notification.VISIBILITY_SECRET
                },
            )
        }
    }

    private fun buildMonitorNotification(title: String, text: String): Notification {
        val openIntent = PendingIntent.getActivity(
            this,
            7702,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, MONITOR_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(openIntent)
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }

    private fun promoteForeground(title: String, text: String) {
        val notif = buildMonitorNotification(title, text)
        if (!startedForeground) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        MONITOR_NOTIF_ID,
                        notif,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                    )
                } else {
                    startForeground(MONITOR_NOTIF_ID, notif)
                }
                startedForeground = true
            } catch (e: Exception) {
                Log.e(TAG, "startForeground error: $e")
                addNativeLog(this, "خطأ startForeground: ${e.message}")
                stopSelf()
            }
        } else {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.notify(MONITOR_NOTIF_ID, notif)
        }
    }

    @SuppressLint("MissingPermission")
    private fun startLocationUpdates() {
        if (!hasLocationPermission(this)) return

        try {
            val req = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 30_000L)
                .setMinUpdateIntervalMillis(15_000L)
                .setMinUpdateDistanceMeters(10f)
                .build()
            fusedClient.requestLocationUpdates(req, fusedCallback, Looper.getMainLooper())
        } catch (e: Exception) {
            addNativeLog(this, "فشل FusedLocation، تفعيل GPS البديل: ${e.message}")
            try {
                locationManager?.let { lm ->
                    if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                        lm.requestLocationUpdates(
                            LocationManager.GPS_PROVIDER,
                            30_000L,
                            15f,
                            legacyListener,
                            Looper.getMainLooper(),
                        )
                    }
                }
            } catch (_: Exception) {}
        }

        requestSingleFusedFix()
    }

    @SuppressLint("MissingPermission")
    private fun requestSingleFusedFix() {
        if (!hasLocationPermission(this)) return
        try {
            fusedClient.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    if (loc != null) handleLocation(loc, "FusedNow")
                }
        } catch (_: Exception) {}
    }

    private fun handleLocation(location: Location, provider: String) {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wl = try {
            pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Basmati:EvalLock")?.apply {
                acquire(5_000L)
            }
        } catch (_: Exception) {
            null
        }
        try {
            evaluatePosition(location.latitude, location.longitude, location.accuracy, provider)
        } finally {
            try {
                if (wl?.isHeld == true) wl.release()
            } catch (_: Exception) {}
        }
    }

    private fun currentWifiSsid(): String? {
        return try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager ?: return null
            @Suppress("DEPRECATION")
            val raw = wm.connectionInfo?.ssid ?: return null
            val cleaned = raw.trim().removePrefix("\"").removeSuffix("\"").trim()
            if (cleaned.isEmpty() || cleaned.equals("<unknown ssid>", ignoreCase = true) || cleaned == "0x") null
            else cleaned
        } catch (_: Exception) {
            null
        }
    }

    private fun checkWifiOnly() {
        val nowMs = System.currentTimeMillis()
        if (nowMs - lastWifiCheckMs < 20_000L) return
        lastWifiCheckMs = nowMs
        val ssid = currentWifiSsid() ?: return

        synchronized(lock) {
            val prefs = getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            val locsRaw = prefs.getString(KEY_LOCATIONS, null) ?: return
            val settingsRaw = prefs.getString(KEY_SETTINGS, null)
            val settings = if (settingsRaw != null) try { JSONObject(settingsRaw) } catch (_: Exception) { JSONObject() } else JSONObject()
            if (!settings.optBoolean("isMonitoringActive", true)) return
            val hysteresis = settings.optDouble("hysteresisMeters", 25.0)
            val globalSched = settings.optJSONObject("globalSchedule")
            val isEn = settings.optString("languageCode", "ar") == "en"
            val enableSound = settings.optBoolean("enableSound", true)
            val enableVibration = settings.optBoolean("enableVibration", true)

            val locs = try { JSONArray(locsRaw) } catch (_: Exception) { return }
            var changed = false
            val nowCal = Calendar.getInstance()

            for (i in 0 until locs.length()) {
                val loc = locs.optJSONObject(i) ?: continue
                if (!loc.optBoolean("isEnabled", true)) continue
                if (loc.optBoolean("currentlyInside", false)) continue
                val targetSsid = loc.optString("wifiSsid", "").trim().removePrefix("\"").removeSuffix("\"")
                if (targetSsid.isEmpty() || !targetSsid.equals(ssid, ignoreCase = true)) continue

                loc.put("currentlyInside", true)
                loc.put("lastTransitionAt", isoNow(nowCal.time))
                changed = true

                val skipReason = checkShouldAlert(loc, "enter", settings, globalSched, nowCal)
                val name = loc.optString("name", "موقع عمل")
                if (skipReason != null) {
                    addNativeLog(this, "تخطي Wi-Fi ($name): $skipReason")
                    continue
                }
                triggerNativeAlert(
                    prefs = prefs,
                    loc = loc,
                    eventType = "enter",
                    distanceMeters = 0.0,
                    nowCal = nowCal,
                    globalSched = globalSched,
                    isEn = isEn,
                    enableSound = enableSound,
                    enableVibration = enableVibration,
                    note = if (isEn) "Detected via Wi-Fi ($ssid)" else "تم الرصد عبر Wi-Fi ($ssid)",
                )
            }
            if (changed) {
                prefs.edit().putString(KEY_LOCATIONS, locs.toString()).commit()
            }
            // Unused warning guard
            @Suppress("UNUSED_EXPRESSION")
            hysteresis
        }
    }

    private fun hasRecentConfirmedEvent(
        prefs: android.content.SharedPreferences,
        locId: String,
        eventType: String,
        withinMs: Long,
    ): Boolean {
        return try {
            val arr = JSONArray(prefs.getString(KEY_RECORDS, "[]") ?: "[]")
            val parser = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US)
            val nowMs = System.currentTimeMillis()
            for (i in 0 until min(arr.length(), 25)) {
                val r = arr.optJSONObject(i) ?: continue
                if (r.optBoolean("isSimulated", false)) continue
                if (r.optString("locationId") != locId) continue
                if (r.optString("eventType") != eventType) continue
                if (r.optString("status") != "confirmed") continue
                val tsRaw = r.optString("triggeredAt", "")
                if (tsRaw.length >= 19) {
                    val dt = parser.parse(tsRaw.substring(0, 19)) ?: continue
                    if (nowMs - dt.time in 0..withinMs) return true
                }
            }
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun evaluatePosition(lat: Double, lon: Double, accuracy: Float, provider: String) {
        synchronized(lock) {
            if (provider.startsWith("Fused")) {
                lastFusedFixMs = System.currentTimeMillis()
            }
            val prefs = getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            val locsRaw = prefs.getString(KEY_LOCATIONS, null) ?: return
            val settingsRaw = prefs.getString(KEY_SETTINGS, null)
            val settings = if (settingsRaw != null) try { JSONObject(settingsRaw) } catch (_: Exception) { JSONObject() } else JSONObject()
            if (!settings.optBoolean("isMonitoringActive", true)) {
                stopSelf()
                return
            }

            val hysteresis = settings.optDouble("hysteresisMeters", 25.0)
            lastSmartSaver = settings.optBoolean("smartBatterySaver", true)
            val globalSched = settings.optJSONObject("globalSchedule")
            val isEn = settings.optString("languageCode", "ar") == "en"
            val enableSound = settings.optBoolean("enableSound", true)
            val enableVibration = settings.optBoolean("enableVibration", true)
            val locs = try { JSONArray(locsRaw) } catch (_: Exception) { return }
            val nowCal = Calendar.getInstance()
            val nowMs = nowCal.timeInMillis
            val wifiSsid = currentWifiSsid()

            var nearestDist = Double.MAX_VALUE
            var nearestName = ""
            var changed = false

            // نرفض القراءات الضعيفة (أبراج المحمول) عند اتخاذ قرار دخول أو خروج حتى لا يحدث تكرار.
            val reliableFix = accuracy <= 100f

            for (i in 0 until locs.length()) {
                val loc = locs.optJSONObject(i) ?: continue
                if (!loc.optBoolean("isEnabled", true)) continue
                val locId = loc.optString("id", "")
                val name = loc.optString("name", "موقع عمل")
                val wasInside = loc.optBoolean("currentlyInside", false)
                val targetSsid = loc.optString("wifiSsid", "").trim().removePrefix("\"").removeSuffix("\"")
                val onWorkWifi = wifiSsid != null && targetSsid.isNotEmpty() && wifiSsid.equals(targetSsid, ignoreCase = true)

                val dist = distanceToLocation(loc, lat, lon)
                if (dist < nearestDist) {
                    nearestDist = dist
                    nearestName = name
                }

                if (!reliableFix) continue

                val exitHyst = max(hysteresis, 45.0)
                val isInside = isInsideLocation(loc, lat, lon, wasInside, exitHyst)

                if (wasInside == isInside) {
                    if (isInside) pendingExitAtMs.remove(locId)
                    continue
                }

                // إذا كنت متصلاً بواي فاي العمل، نتجاهل أي قراءة GPS تقول إنك خرجت!
                if (!isInside && onWorkWifi) {
                    pendingExitAtMs.remove(locId)
                    continue
                }

                // تأكيد الخروج بقراءتين متتاليتين يفصل بينهما 25 ثانية على الأقل لمنع التذبذب داخل المبنى.
                if (!isInside) {
                    val firstOutside = pendingExitAtMs[locId]
                    if (firstOutside == null) {
                        pendingExitAtMs[locId] = nowMs
                        continue
                    }
                    if (nowMs - firstOutside < 25_000L) {
                        continue
                    }
                    pendingExitAtMs.remove(locId)
                } else {
                    pendingExitAtMs.remove(locId)
                }

                val eventType = if (isInside) "enter" else "exit"
                loc.put("currentlyInside", isInside)
                loc.put("lastTransitionAt", isoNow(nowCal.time))
                changed = true

                // منع تكرار نفس نوع الإشعار لنفس الموقع خلال 10 دقائق.
                val cooldownKey = "$locId:$eventType"
                val prevAlert = lastAlertAtMs[cooldownKey] ?: 0L
                if (nowMs - prevAlert < 10 * 60_000L) {
                    addNativeLog(this, "تخطي تكرار $eventType ($name): داخل فترة التهدئة (10 د)")
                    continue
                }

                // لو المستخدم أكّد بصمة الحضور بالفعل خلال آخر 3 ساعات، لا نرسل إشعار حضور مرة أخرى!
                if (eventType == "enter" && hasRecentConfirmedEvent(prefs, locId, "enter", 3 * 60 * 60_000L)) {
                    addNativeLog(this, "تخطي حضور ($name): تم تأكيد بصمة الحضور مسبقاً")
                    continue
                }

                val skipReason = checkShouldAlert(loc, eventType, settings, globalSched, nowCal)
                if (skipReason != null) {
                    addNativeLog(
                        this,
                        "تخطي ${if (isInside) "حضور" else "انصراف"} ($name) [${dist.toInt()}م]: $skipReason",
                    )
                    continue
                }

                lastAlertAtMs[cooldownKey] = nowMs
                triggerNativeAlert(
                    prefs = prefs,
                    loc = loc,
                    eventType = eventType,
                    distanceMeters = dist,
                    nowCal = nowCal,
                    globalSched = globalSched,
                    isEn = isEn,
                    enableSound = enableSound,
                    enableVibration = enableVibration,
                    note = if (isEn) "Background auto-detect ($provider)" else "رصد تلقائي بالخلفية ($provider)",
                )
            }

            if (changed) {
                prefs.edit().putString(KEY_LOCATIONS, locs.toString()).commit()
            }
            lastNearestDistance = nearestDist

            val nativePrefs = getSharedPreferences(NATIVE_PREFS, Context.MODE_PRIVATE)
            nativePrefs.edit()
                .putLong("last_fix_at", nowCal.timeInMillis)
                .putFloat("last_distance", if (nearestDist < Double.MAX_VALUE) nearestDist.toFloat() else -1f)
                .putString("last_location_name", nearestName.ifEmpty { null })
                .putString("last_provider", "$provider (±${accuracy.toInt()}م)")
                .apply()

            if (nearestName.isNotEmpty()) {
                val timeStr = SimpleDateFormat("HH:mm", Locale.US).format(nowCal.time)
                val distTxt = if (nearestDist >= 1000.0) {
                    String.format(Locale.US, "%.1f", nearestDist / 1000.0) + (if (isEn) "km" else "كم")
                } else {
                    "${nearestDist.toInt()}" + (if (isEn) "m" else "م")
                }
                val title = if (isEn) "Basmati • $distTxt ($timeStr)" else "بصمتي • $distTxt ($timeStr)"
                promoteForeground(title, "")
            }
        }
    }

    private fun triggerNativeAlert(
        prefs: android.content.SharedPreferences,
        loc: JSONObject,
        eventType: String,
        distanceMeters: Double,
        nowCal: Calendar,
        globalSched: JSONObject?,
        isEn: Boolean,
        enableSound: Boolean,
        enableVibration: Boolean,
        note: String,
    ) {
        val recordId = UUID.randomUUID().toString()
        val locId = loc.optString("id", "")
        val locName = loc.optString("name", "موقع عمل")
        val alertModeKey = if (eventType == "enter") "enterAlertMode" else "exitAlertMode"
        val alertMode = loc.optString(alertModeKey, "repeatingAlarm")
        val repeatMin = loc.optInt("repeatIntervalMinutes", 2)
        val maxRepeats = loc.optInt("maxRepeats", 10)
        val sched = loc.optJSONObject("customSchedule") ?: globalSched
        val lateMinutes = if (eventType == "enter" && sched != null) calculateLateMinutes(sched, nowCal) else null
        val nowIso = isoNow(nowCal.time)

        val record = JSONObject().apply {
            put("id", recordId)
            put("locationId", locId)
            put("locationName", locName)
            put("eventType", eventType)
            put("triggeredAt", nowIso)
            put("confirmedAt", JSONObject.NULL)
            put("status", "pending")
            put("distanceMeters", distanceMeters)
            put("isSimulated", false)
            put("note", note)
            put("lateMinutes", lateMinutes ?: JSONObject.NULL)
            put("photoPath", JSONObject.NULL)
        }

        val recordsArr = try {
            JSONArray(prefs.getString(KEY_RECORDS, "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        val nextRecords = JSONArray()
        nextRecords.put(record)
        for (i in 0 until recordsArr.length()) {
            nextRecords.put(recordsArr.opt(i))
        }

        val pending = JSONObject().apply {
            put("recordId", recordId)
            put("locationId", locId)
            put("locationName", locName)
            put("eventType", eventType)
            put("alertMode", alertMode)
            put("repeatIntervalMinutes", repeatMin)
            put("startedAt", nowIso)
            put("snoozedUntil", JSONObject.NULL)
        }

        prefs.edit()
            .putString(KEY_RECORDS, nextRecords.toString())
            .putString(KEY_PENDING, pending.toString())
            .commit()

        cancelNativeAlerts(this)
        showAlertNotification(
            context = this,
            recordId = recordId,
            locationId = locId,
            locationName = locName,
            eventType = eventType,
            alertMode = alertMode,
            repeatIntervalMinutes = repeatMin,
            isEn = isEn,
            enableSound = enableSound,
            enableVibration = enableVibration,
            repeatIndex = 0,
        )
        if (alertMode == "repeatingAlarm") {
            scheduleNativeRepeats(
                context = this,
                recordId = recordId,
                locationId = locId,
                locationName = locName,
                eventType = eventType,
                alertMode = alertMode,
                repeatIntervalMinutes = repeatMin,
                maxRepeats = maxRepeats,
            )
        }

        val widgetStatus = if (isEn) {
            if (eventType == "enter") "⏰ Punch In Pending!" else "⏰ Punch Out Pending!"
        } else {
            if (eventType == "enter") "⏰ بانتظار بصمة الحضور!" else "⏰ بانتظار بصمة الانصراف!"
        }
        updateWidget(this, widgetStatus, widgetStatus)
        addNativeLog(
            this,
            "تم إطلاق إشعار ${if (eventType == "enter") "حضور" else "انصراف"} ($locName) [${distanceMeters.toInt()}م]",
        )
    }

    // --- حسابات السياج الدائري والمضلع ---
    private fun distanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
        val r = 6371000.0
        val dLat = Math.toRadians(lat2 - lat1)
        val dLon = Math.toRadians(lon2 - lon1)
        val a = sin(dLat / 2) * sin(dLat / 2) +
            cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) *
            sin(dLon / 2) * sin(dLon / 2)
        val c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return r * c
    }

    private fun isPointInPolygon(lat: Double, lon: Double, poly: JSONArray): Boolean {
        if (poly.length() < 3) return false
        var inside = false
        var j = poly.length() - 1
        for (i in 0 until poly.length()) {
            val pi = poly.optJSONObject(i) ?: continue
            val pj = poly.optJSONObject(j) ?: continue
            val yi = pi.optDouble("lat")
            val xi = pi.optDouble("lng")
            val yj = pj.optDouble("lat")
            val xj = pj.optDouble("lng")
            val denom = if ((yj - yi) == 0.0) 1e-12 else (yj - yi)
            val intersects = ((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / denom + xi)
            if (intersects) inside = !inside
            j = i
        }
        return inside
    }

    private fun distanceToPolygonMeters(lat: Double, lon: Double, poly: JSONArray): Double {
        if (poly.length() == 0) return Double.MAX_VALUE
        val metersPerDegLat = 111320.0
        val metersPerDegLon = 111320.0 * cos(Math.toRadians(lat))
        var best = Double.MAX_VALUE
        for (i in 0 until poly.length()) {
            val a = poly.optJSONObject(i) ?: continue
            val b = poly.optJSONObject((i + 1) % poly.length()) ?: continue
            val ax = (a.optDouble("lng") - lon) * metersPerDegLon
            val ay = (a.optDouble("lat") - lat) * metersPerDegLat
            val bx = (b.optDouble("lng") - lon) * metersPerDegLon
            val by = (b.optDouble("lat") - lat) * metersPerDegLat
            val dx = bx - ax
            val dy = by - ay
            val lenSq = dx * dx + dy * dy
            val t = if (lenSq == 0.0) 0.0 else ((-ax * dx - ay * dy) / lenSq).coerceIn(0.0, 1.0)
            val px = ax + t * dx
            val py = ay + t * dy
            val dist = sqrt(px * px + py * py)
            if (dist < best) best = dist
        }
        return best
    }

    private fun isPolygonLoc(loc: JSONObject): Boolean {
        val shape = loc.optString("shape", "circle")
        val poly = loc.optJSONArray("polygonPoints")
        return shape == "polygon" && poly != null && poly.length() >= 3
    }

    private fun distanceToLocation(loc: JSONObject, lat: Double, lon: Double): Double {
        if (isPolygonLoc(loc)) {
            val poly = loc.getJSONArray("polygonPoints")
            if (isPointInPolygon(lat, lon, poly)) return 0.0
            return distanceToPolygonMeters(lat, lon, poly)
        }
        return distanceMeters(lat, lon, loc.optDouble("latitude"), loc.optDouble("longitude"))
    }

    private fun isInsideLocation(
        loc: JSONObject,
        lat: Double,
        lon: Double,
        wasInside: Boolean,
        hysteresis: Double,
    ): Boolean {
        if (isPolygonLoc(loc)) {
            val poly = loc.getJSONArray("polygonPoints")
            if (isPointInPolygon(lat, lon, poly)) return true
            if (!wasInside) return false
            return distanceToPolygonMeters(lat, lon, poly) <= hysteresis
        }
        val radius = loc.optDouble("radiusMeters", 150.0)
        val dist = distanceMeters(lat, lon, loc.optDouble("latitude"), loc.optDouble("longitude"))
        return if (wasInside) dist <= (radius + hysteresis) else dist <= radius
    }

    // --- فحص جدول العمل والورديات والتقويم ---
    private fun checkShouldAlert(
        loc: JSONObject,
        eventType: String,
        settings: JSONObject,
        globalSched: JSONObject?,
        nowCal: Calendar,
    ): String? {
        if (!settings.optBoolean("isMonitoringActive", true)) return "المراقبة متوقفة"
        if (!loc.optBoolean("isEnabled", true)) return "الموقع غير مفعّل"
        if (eventType == "enter" && !loc.optBoolean("notifyOnEnter", true)) return "تنبيه الوصول معطّل"
        if (eventType == "exit" && !loc.optBoolean("notifyOnExit", true)) return "تنبيه المغادرة معطّل"
        if (settings.optBoolean("skipEgyptianHolidays", true)) {
            val egyptHolidays = setOf(
                "2026-01-07", "2026-01-25", "2026-03-20", "2026-03-21", "2026-03-22",
                "2026-04-13", "2026-04-25", "2026-05-01", "2026-05-26", "2026-05-27",
                "2026-05-28", "2026-05-29", "2026-06-16", "2026-06-30", "2026-07-23",
                "2026-08-25", "2026-10-06",
                "2027-01-07", "2027-01-25", "2027-03-09", "2027-03-10", "2027-03-11",
                "2027-04-25", "2027-05-01", "2027-05-03", "2027-05-16", "2027-05-17",
                "2027-05-18", "2027-05-19", "2027-06-06", "2027-06-30", "2027-07-23",
                "2027-08-15", "2027-10-06",
            )
            if (egyptHolidays.contains(dateKey(nowCal))) {
                return "إجازة رسمية في مصر"
            }
        }
        if (loc.optBoolean("useSchedule", true)) {
            val sched = loc.optJSONObject("customSchedule") ?: globalSched
            if (sched != null && !isWithinSchedule(sched, nowCal)) {
                return "خارج أيام أو ساعات العمل"
            }
        }
        return null
    }

    private fun isoWeekday(cal: Calendar): Int = when (cal.get(Calendar.DAY_OF_WEEK)) {
        Calendar.MONDAY -> 1
        Calendar.TUESDAY -> 2
        Calendar.WEDNESDAY -> 3
        Calendar.THURSDAY -> 4
        Calendar.FRIDAY -> 5
        Calendar.SATURDAY -> 6
        else -> 7
    }

    private fun dateKey(cal: Calendar): String {
        val y = cal.get(Calendar.YEAR)
        val m = cal.get(Calendar.MONTH) + 1
        val d = cal.get(Calendar.DAY_OF_MONTH)
        return String.format(Locale.US, "%04d-%02d-%02d", y, m, d)
    }

    private fun assignmentForDate(sched: JSONObject, cal: Calendar): JSONObject? {
        val arr = sched.optJSONArray("calendarAssignments") ?: return null
        val key = dateKey(cal)
        for (i in arr.length() - 1 downTo 0) {
            val a = arr.optJSONObject(i) ?: continue
            val s = a.optString("startDate", "")
            val e = a.optString("endDate", s)
            if (s.isNotEmpty() && key >= s && key <= e) return a
        }
        return null
    }

    private data class ShiftWin(val index: Int, val startMin: Int, val durMin: Int) {
        fun matches(nowMin: Int, bufBefore: Int, bufAfter: Int, fromPrev: Boolean): Boolean {
            val ws = startMin - bufBefore
            val we = startMin + durMin + bufAfter
            return if (!fromPrev) nowMin in ws..we else (we > 1440 && (nowMin + 1440) <= we)
        }
    }

    private fun getShifts(sched: JSONObject): List<ShiftWin> {
        val sys = sched.optString("shiftSystem", "fixed")
        val anchor = sched.optInt("firstShiftStartHour", 7) * 60 + sched.optInt("firstShiftStartMinute", 0)
        return when (sys) {
            "threeShifts8h" -> listOf(
                ShiftWin(0, anchor % 1440, 480),
                ShiftWin(1, (anchor + 480) % 1440, 480),
                ShiftWin(2, (anchor + 960) % 1440, 480),
            )
            "twoShifts12h" -> listOf(
                ShiftWin(0, anchor % 1440, 720),
                ShiftWin(1, (anchor + 720) % 1440, 720),
            )
            else -> {
                val start = sched.optInt("startHour", 8) * 60 + sched.optInt("startMinute", 0)
                val end = sched.optInt("endHour", 16) * 60 + sched.optInt("endMinute", 0)
                val dur = if (end > start) end - start else (1440 - start) + end
                listOf(ShiftWin(0, start, dur))
            }
        }
    }

    private fun activeShiftIndices(sched: JSONObject): Set<Int> {
        val arr = sched.optJSONArray("activeShiftIndices") ?: return setOf(0, 1, 2)
        val out = mutableSetOf<Int>()
        for (i in 0 until arr.length()) out.add(arr.optInt(i))
        return out
    }

    private fun workingDaysSet(sched: JSONObject): Set<Int> {
        val arr = sched.optJSONArray("workingDays") ?: return setOf(1, 2, 3, 4, 6, 7)
        val out = mutableSetOf<Int>()
        for (i in 0 until arr.length()) out.add(arr.optInt(i))
        return out
    }

    private fun isWithinSchedule(sched: JSONObject, cal: Calendar): Boolean {
        val nowMin = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val bufBefore = sched.optInt("bufferMinutesBefore", 45)
        val bufAfter = sched.optInt("bufferMinutesAfter", 45)
        val allShifts = getShifts(sched)
        val activeIdx = activeShiftIndices(sched)
        val activeShifts = allShifts.filter { activeIdx.contains(it.index) || sched.optString("shiftSystem", "fixed") == "fixed" }
        val workDays = workingDaysSet(sched)

        val todayAssign = assignmentForDate(sched, cal)
        if (todayAssign != null) {
            val idx = todayAssign.optInt("shiftIndex", 0)
            if (idx >= 0) {
                val s = allShifts.firstOrNull { it.index == idx }
                if (s != null && s.matches(nowMin, bufBefore, bufAfter, false)) return true
            }
        } else if (workDays.contains(isoWeekday(cal))) {
            if (activeShifts.any { it.matches(nowMin, bufBefore, bufAfter, false) }) return true
        }

        val prev = (cal.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, -1) }
        val yestAssign = assignmentForDate(sched, prev)
        if (yestAssign != null) {
            val idx = yestAssign.optInt("shiftIndex", 0)
            if (idx >= 0) {
                val s = allShifts.firstOrNull { it.index == idx }
                if (s != null && s.matches(nowMin, bufBefore, bufAfter, true)) return true
            }
        } else if (workDays.contains(isoWeekday(prev))) {
            if (activeShifts.any { it.matches(nowMin, bufBefore, bufAfter, true) }) return true
        }

        return false
    }

    private fun calculateLateMinutes(sched: JSONObject, cal: Calendar): Int? {
        val todayAssign = assignmentForDate(sched, cal)
        if (todayAssign != null && todayAssign.optInt("shiftIndex", 0) < 0) return null
        val nowMin = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val bufBefore = sched.optInt("bufferMinutesBefore", 45)
        val grace = sched.optInt("graceMinutes", 15)
        val allShifts = getShifts(sched)
        val candidates = if (todayAssign != null) {
            val idx = todayAssign.optInt("shiftIndex", 0)
            allShifts.filter { it.index == idx }.ifEmpty { allShifts }
        } else {
            allShifts
        }

        var bestDiff: Int? = null
        for (shift in candidates) {
            var diff = nowMin - shift.startMin
            if (diff > 720) diff -= 1440
            if (diff < -720) diff += 1440
            val earlyLimit = -(bufBefore + 30)
            val lateLimit = min(240, shift.durMin / 2)
            if (diff < earlyLimit || diff > lateLimit) continue
            if (bestDiff == null || kotlin.math.abs(diff) < kotlin.math.abs(bestDiff)) {
                bestDiff = diff
            }
        }
        val d = bestDiff ?: return null
        return if (d <= grace) 0 else d
    }

    private fun isoNow(date: Date): String =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).format(date)
}
