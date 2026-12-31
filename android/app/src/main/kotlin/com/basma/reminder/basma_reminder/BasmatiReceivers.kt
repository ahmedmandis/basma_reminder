package com.basma.reminder.basma_reminder

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * يعيد تشغيل خدمة المراقبة الأصلية بعد إعادة تشغيل الجهاز أو تحديث التطبيق أو عبر الـ Watchdog.
 */
class BasmatiBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        BasmatiMonitorService.addNativeLog(
            context,
            "استلام حدث النظام (${intent.action}) — تشغيل خدمة المراقبة",
        )
        BasmatiMonitorService.startIfNeeded(context)
    }
}

/**
 * يعالج أزرار الإشعار («تمت البصمة ✓» / «غفوة 5 دقائق») وتكرار المنبه مباشرة في Kotlin.
 */
class BasmatiAlertActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_CONFIRM = "com.basma.reminder.action.CONFIRM_PUNCH"
        const val ACTION_SNOOZE = "com.basma.reminder.action.SNOOZE_5"
        const val ACTION_REPEAT = "com.basma.reminder.action.REPEAT_ALERT"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences(BasmatiMonitorService.FLUTTER_PREFS, Context.MODE_PRIVATE)
        val settings = try {
            JSONObject(prefs.getString(BasmatiMonitorService.KEY_SETTINGS, "{}") ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        val isEn = settings.optString("languageCode", "ar") == "en"
        val enableSound = settings.optBoolean("enableSound", true)
        val enableVibration = settings.optBoolean("enableVibration", true)

        when (intent.action) {
            ACTION_CONFIRM -> {
                BasmatiMonitorService.cancelNativeAlerts(context)
                val recordId = intent.getStringExtra("recordId") ?: ""
                if (recordId.isNotEmpty()) {
                    try {
                        val arr = JSONArray(prefs.getString(BasmatiMonitorService.KEY_RECORDS, "[]") ?: "[]")
                        val nowIso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).format(Date())
                        for (i in 0 until arr.length()) {
                            val obj = arr.optJSONObject(i) ?: continue
                            if (obj.optString("id") == recordId) {
                                obj.put("status", "confirmed")
                                obj.put("confirmedAt", nowIso)
                                break
                            }
                        }
                        prefs.edit()
                            .putString(BasmatiMonitorService.KEY_RECORDS, arr.toString())
                            .remove(BasmatiMonitorService.KEY_PENDING)
                            .commit()
                    } catch (_: Exception) {}
                } else {
                    prefs.edit().remove(BasmatiMonitorService.KEY_PENDING).commit()
                }
                BasmatiMonitorService.updateWidget(
                    context,
                    null,
                    if (isEn) "Confirmed ✓" else "تمت البصمة ✓",
                )
            }

            ACTION_SNOOZE -> {
                BasmatiMonitorService.cancelNativeAlerts(context)
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                val repeatIntent = Intent(context, BasmatiAlertActionReceiver::class.java).apply {
                    action = ACTION_REPEAT
                    putExtra("recordId", intent.getStringExtra("recordId") ?: "")
                    putExtra("locationId", intent.getStringExtra("locationId") ?: "")
                    putExtra("locationName", intent.getStringExtra("locationName") ?: "موقع عمل")
                    putExtra("eventType", intent.getStringExtra("eventType") ?: "enter")
                    putExtra("alertMode", intent.getStringExtra("alertMode") ?: "repeatingAlarm")
                    putExtra("repeatIntervalMinutes", intent.getIntExtra("repeatIntervalMinutes", 2))
                    putExtra("repeatIndex", 1)
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    BasmatiMonitorService.REPEAT_BASE_ID + 1,
                    repeatIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                val triggerAt = System.currentTimeMillis() + 5 * 60_000L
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

            ACTION_REPEAT -> {
                // إذا تم تأكيد البصمة بالفعل، نلغي التكرار بصمت.
                if (!prefs.contains(BasmatiMonitorService.KEY_PENDING)) return
                BasmatiMonitorService.showAlertNotification(
                    context = context,
                    recordId = intent.getStringExtra("recordId") ?: "",
                    locationId = intent.getStringExtra("locationId") ?: "",
                    locationName = intent.getStringExtra("locationName") ?: "موقع عمل",
                    eventType = intent.getStringExtra("eventType") ?: "enter",
                    alertMode = intent.getStringExtra("alertMode") ?: "repeatingAlarm",
                    repeatIntervalMinutes = intent.getIntExtra("repeatIntervalMinutes", 2),
                    isEn = isEn,
                    enableSound = enableSound,
                    enableVibration = enableVibration,
                    repeatIndex = intent.getIntExtra("repeatIndex", 1),
                )
            }
        }
    }
}
