package com.basma.reminder.basma_reminder

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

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

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.basmati_widget).apply {
                setTextViewText(R.id.widget_title, title)
                setTextViewText(R.id.widget_shift, shift)
                setTextViewText(R.id.widget_status, status)
                setTextViewText(R.id.widget_btn_confirm, btnConfirmText)
                setTextViewText(R.id.widget_btn_dayoff, btnDayOffText)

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
}
