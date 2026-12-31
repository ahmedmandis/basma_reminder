package com.basma.reminder.basma_reminder

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.basma.reminder/monitor",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    BasmatiMonitorService.startIfNeeded(applicationContext)
                    result.success(BasmatiMonitorService.isRunning)
                }
                "stopService" -> {
                    BasmatiMonitorService.stop(applicationContext)
                    result.success(true)
                }
                "getStatus" -> {
                    result.success(BasmatiMonitorService.getStatusMap(applicationContext))
                }
                "clearLogs" -> {
                    BasmatiMonitorService.clearNativeLogs(applicationContext)
                    result.success(true)
                }
                "cancelNativeAlarms" -> {
                    BasmatiMonitorService.cancelNativeAlerts(applicationContext)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
