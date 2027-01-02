package com.basma.reminder.basma_reminder

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * ويدجت صغير (2×2) يعرض اسم الوردية وباقي كام ساعة + اليوم الكام مع شريط التقدم.
 */
class BasmatiMiniWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val title = widgetData.getString("title", "بصمتي") ?: "بصمتي"
        val rawShift = widgetData.getString("shift", "بصمتي") ?: "بصمتي"
        // نعرض اسم الوردية المختصر بدون النطاق الطويل ليناسب المقاس الصغير 2×2.
        val shortShift = rawShift.substringBefore("(").trim().ifEmpty { rawShift }

        val fallbackDaysInfo = widgetData.getString("days_info", "") ?: ""
        val fallbackTimeLeft = widgetData.getString("time_left", "") ?: ""
        val fallbackProgress = widgetData.getString("progress_percent", "-1")?.toIntOrNull() ?: -1

        val live = BasmatiWidgetProvider.computeLiveProgress(
            widgetData = widgetData,
            fallbackDaysInfo = fallbackDaysInfo,
            fallbackTimeLeft = fallbackTimeLeft,
            fallbackProgress = fallbackProgress,
        )
        val shortDays = live.daysInfo.substringBefore("•").trim()
        val timeDisplay = live.timeLeft.ifEmpty { widgetData.getString("status", "") ?: "" }

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.basmati_widget_mini).apply {
                setTextViewText(R.id.mini_title, title)
                setTextViewText(R.id.mini_shift, shortShift)
                setTextViewText(R.id.mini_time_left, timeDisplay)
                setTextViewText(R.id.mini_days, shortDays)
                setViewVisibility(
                    R.id.mini_days,
                    if (shortDays.isNotEmpty()) View.VISIBLE else View.GONE,
                )
                if (live.progressPercent >= 0) {
                    setViewVisibility(R.id.mini_progress, View.VISIBLE)
                    setProgressBar(R.id.mini_progress, 100, live.progressPercent.coerceIn(0, 100), false)
                } else {
                    setViewVisibility(R.id.mini_progress, View.GONE)
                }

                val openAppIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                )
                setOnClickPendingIntent(R.id.widget_mini_root, openAppIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
