package com.basma.reminder.basma_reminder

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

class BasmatiWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val title = widgetData.getString("title", "بصمتي") ?: "بصمتي"
        val shift = widgetData.getString("shift", "اضغط لفتح التطبيق") ?: ""
        val status = widgetData.getString("status", "بانتظار البصمة") ?: ""
        val btnConfirmText = widgetData.getString("btn_confirm", "تمت البصمة ✓") ?: "تمت البصمة ✓"
        val btnDayOffText = widgetData.getString("btn_dayoff", "إجازة اليوم") ?: "إجازة اليوم"

        val fallbackDaysInfo = widgetData.getString("days_info", "") ?: ""
        val fallbackTimeLeft = widgetData.getString("time_left", "") ?: ""
        val fallbackProgress = widgetData.getString("progress_percent", "-1")?.toIntOrNull() ?: -1

        val live = computeLiveProgress(
            widgetData = widgetData,
            fallbackDaysInfo = fallbackDaysInfo,
            fallbackTimeLeft = fallbackTimeLeft,
            fallbackProgress = fallbackProgress,
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.basmati_widget).apply {
                setTextViewText(R.id.widget_title, title)
                setTextViewText(R.id.widget_shift, shift)
                setTextViewText(R.id.widget_status, status)
                setTextViewText(R.id.widget_btn_confirm, btnConfirmText)
                setTextViewText(R.id.widget_btn_dayoff, btnDayOffText)

                val showInfoBox = live.daysInfo.isNotEmpty() || live.timeLeft.isNotEmpty() || live.progressPercent >= 0
                setViewVisibility(R.id.widget_info_box, if (showInfoBox) View.VISIBLE else View.GONE)

                setTextViewText(R.id.widget_days_info, live.daysInfo)
                setViewVisibility(
                    R.id.widget_days_info,
                    if (live.daysInfo.isNotEmpty()) View.VISIBLE else View.GONE,
                )

                setTextViewText(R.id.widget_time_left, live.timeLeft)
                setViewVisibility(
                    R.id.widget_time_left,
                    if (live.timeLeft.isNotEmpty()) View.VISIBLE else View.GONE,
                )

                if (live.progressPercent >= 0) {
                    setViewVisibility(R.id.widget_progress, View.VISIBLE)
                    setProgressBar(R.id.widget_progress, 100, live.progressPercent.coerceIn(0, 100), false)
                } else {
                    setViewVisibility(R.id.widget_progress, View.GONE)
                }

                // الضغط على جسم الويدجت يفتح التطبيق
                val openAppIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                )
                setOnClickPendingIntent(R.id.widget_root, openAppIntent)

                // زر «تمت البصمة ✓» في الخلفية
                val confirmIntent = HomeWidgetBackgroundIntent.getBroadcast(
                    context,
                    Uri.parse("basmati://confirm"),
                )
                setOnClickPendingIntent(R.id.widget_btn_confirm, confirmIntent)

                // زر «إجازة اليوم» في الخلفية
                val dayOffIntent = HomeWidgetBackgroundIntent.getBroadcast(
                    context,
                    Uri.parse("basmati://dayoff"),
                )
                setOnClickPendingIntent(R.id.widget_btn_dayoff, dayOffIntent)
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    companion object {
        internal data class LiveProgress(
            val daysInfo: String,
            val timeLeft: String,
            val progressPercent: Int,
        )

        internal fun computeLiveProgress(
            widgetData: SharedPreferences,
            fallbackDaysInfo: String,
            fallbackTimeLeft: String,
            fallbackProgress: Int,
        ): LiveProgress {
        return try {
            val isEn = widgetData.getString("meta_is_en", "0") == "1"
            val isDayOff = widgetData.getString("meta_is_day_off", "0") == "1"
            val rangeStartStr = widgetData.getString("meta_range_start", "") ?: ""
            val rangeEndStr = widgetData.getString("meta_range_end", "") ?: ""
            val upcomingStartStr = widgetData.getString("meta_upcoming_start", "") ?: ""
            val winStartMin = widgetData.getString("meta_window_start_min", "")?.toIntOrNull()
            val winDurMin = widgetData.getString("meta_window_duration_min", "")?.toIntOrNull()

            if (rangeStartStr.isEmpty() && upcomingStartStr.isEmpty() && winStartMin == null) {
                return LiveProgress(fallbackDaysInfo, fallbackTimeLeft, fallbackProgress)
            }

            val nowCal = Calendar.getInstance()
            val todayCal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }

            var daysInfo = fallbackDaysInfo
            var progressPercent = -1

            val startCal = parseIsoDate(rangeStartStr)
            val endCal = parseIsoDate(rangeEndStr)
            if (startCal != null && endCal != null) {
                val totalDays = daysBetween(startCal, endCal) + 1
                val dayNum = daysBetween(startCal, todayCal) + 1
                val remaining = daysBetween(todayCal, endCal)

                when {
                    dayNum < 1 -> {
                        val until = -dayNum + 1
                        daysInfo = if (until == 1) {
                            if (isEn) "Starts tomorrow" else "الوردية القادمة غداً"
                        } else {
                            if (isEn) "Next shift in ${until}d" else "القادمة بعد ${formatArabicDays(until)}"
                        }
                    }
                    remaining < 0 -> {
                        daysInfo = if (isEn) "Period ended" else "انتهت مدة الوردية"
                    }
                    totalDays == 1 -> {
                        daysInfo = if (isDayOff) {
                            if (isEn) "Day Off (1 day)" else "إجازة اليوم"
                        } else {
                            if (isEn) "Day 1/1" else "اليوم 1/1"
                        }
                        progressPercent = 100
                    }
                    else -> {
                        progressPercent = ((dayNum.toDouble() / totalDays) * 100.0).roundToInt().coerceIn(0, 100)
                        val prefix = if (isDayOff) {
                            if (isEn) "Off $dayNum/$totalDays" else "إجازة $dayNum/$totalDays"
                        } else {
                            if (isEn) "Day $dayNum/$totalDays" else "اليوم $dayNum/$totalDays"
                        }
                        val remText = if (remaining <= 0) {
                            if (isEn) "Last day" else "آخر يوم"
                        } else {
                            if (isEn) "${remaining}d left" else "باقي ${formatArabicDays(remaining)}"
                        }
                        daysInfo = "$prefix • $remText"
                    }
                }
            } else {
                val upcomingCal = parseIsoDate(upcomingStartStr)
                if (upcomingCal != null) {
                    val daysUntil = daysBetween(todayCal, upcomingCal)
                    daysInfo = when {
                        daysUntil <= 0 -> if (isEn) "Starts today" else "تبدأ اليوم"
                        daysUntil == 1 -> if (isEn) "Starts tomorrow" else "الوردية القادمة غداً"
                        else -> if (isEn) "Next shift in ${daysUntil}d" else "القادمة بعد ${formatArabicDays(daysUntil)}"
                    }
                }
            }

            var timeLeft = ""
            if (!isDayOff && winStartMin != null && winDurMin != null && winDurMin > 0) {
                val startHour = (winStartMin / 60) % 24
                val startMinute = winStartMin % 60
                val todayStartMs = Calendar.getInstance().apply {
                    set(Calendar.HOUR_OF_DAY, startHour)
                    set(Calendar.MINUTE, startMinute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                val durMs = winDurMin * 60_000L
                val todayEndMs = todayStartMs + durMs
                val prevStartMs = todayStartMs - TimeUnit.DAYS.toMillis(1)
                val prevEndMs = prevStartMs + durMs
                val nowMs = nowCal.timeInMillis

                when {
                    nowMs in prevStartMs until prevEndMs -> {
                        val fmt = formatDurationCompact(prevEndMs - nowMs, isEn)
                        timeLeft = if (isEn) "$fmt left" else "يخلص بعد $fmt"
                        if (progressPercent < 0) {
                            progressPercent = (((nowMs - prevStartMs).toDouble() / durMs) * 100.0)
                                .roundToInt()
                                .coerceIn(0, 100)
                        }
                    }
                    nowMs in todayStartMs until todayEndMs -> {
                        val fmt = formatDurationCompact(todayEndMs - nowMs, isEn)
                        timeLeft = if (isEn) "$fmt left" else "يخلص بعد $fmt"
                        if (progressPercent < 0) {
                            progressPercent = (((nowMs - todayStartMs).toDouble() / durMs) * 100.0)
                                .roundToInt()
                                .coerceIn(0, 100)
                        }
                    }
                    nowMs < todayStartMs -> {
                        val fmt = formatDurationCompact(todayStartMs - nowMs, isEn)
                        timeLeft = if (isEn) "In $fmt" else "يبدأ بعد $fmt"
                    }
                    else -> {
                        timeLeft = if (isEn) "Shift ended" else "انتهى الشفت"
                    }
                }
            }

            LiveProgress(daysInfo, timeLeft, progressPercent)
        } catch (_: Exception) {
            LiveProgress(fallbackDaysInfo, fallbackTimeLeft, fallbackProgress)
        }
    }

    private fun parseIsoDate(raw: String): Calendar? {
        val parts = raw.trim().split("-")
        if (parts.size != 3) return null
        val y = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        val d = parts[2].toIntOrNull() ?: return null
        return Calendar.getInstance().apply {
            set(Calendar.YEAR, y)
            set(Calendar.MONTH, m - 1)
            set(Calendar.DAY_OF_MONTH, d)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
    }

    private fun daysBetween(start: Calendar, end: Calendar): Int {
        val diffMs = end.timeInMillis - start.timeInMillis
        return (diffMs.toDouble() / TimeUnit.DAYS.toMillis(1)).roundToInt()
    }

    private fun formatArabicDays(count: Int): String = when {
        count == 1 -> "يوم"
        count == 2 -> "يومين"
        count <= 10 -> "$count أيام"
        else -> "$count يوم"
    }

    private fun formatDurationCompact(diffMs: Long, isEn: Boolean): String {
        var totalMinutes = TimeUnit.MILLISECONDS.toMinutes(diffMs)
        if (diffMs > 0 && totalMinutes == 0L) totalMinutes = 1L
        val hours = totalMinutes / 60
        val mins = totalMinutes % 60
        return if (isEn) {
            when {
                hours > 0 && mins > 0 -> "${hours}h ${mins}m"
                hours > 0 -> "${hours}h"
                else -> "${mins}m"
            }
        } else {
            when {
                hours > 0 && mins > 0 -> "$hours س $mins د"
                hours > 0 -> "$hours س"
                else -> "$mins د"
            }
        }
    }
    }
}
