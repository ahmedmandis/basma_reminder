import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeMonitorStatus {
  final bool running;
  final DateTime? lastFixAt;
  final double? lastDistance;
  final String? lastLocationName;
  final String? lastProvider;
  final List<String> logs;

  const NativeMonitorStatus({
    this.running = false,
    this.lastFixAt,
    this.lastDistance,
    this.lastLocationName,
    this.lastProvider,
    this.logs = const [],
  });
}

/// جسر التواصل مع خدمة المراقبة الأصلية في أندرويد (BasmatiMonitorService).
/// تعمل الخدمة خارج محرك Flutter فتستمر حتى بعد إغلاق التطبيق من Recents أو قفل الشاشة.
class NativeMonitorService {
  static const _channel = MethodChannel('com.basma.reminder/monitor');

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  static Future<bool> start() async {
    if (!isSupported) return false;
    try {
      final res = await _channel.invokeMethod<bool>('startService');
      return res ?? false;
    } catch (e) {
      debugPrint('NativeMonitorService.start error: $e');
      return false;
    }
  }

  static Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('stopService');
    } catch (e) {
      debugPrint('NativeMonitorService.stop error: $e');
    }
  }

  static Future<NativeMonitorStatus> getStatus() async {
    if (!isSupported) return const NativeMonitorStatus();
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('getStatus');
      if (map == null) return const NativeMonitorStatus();
      final fixMs = map['lastFixAt'];
      final dist = map['lastDistance'];
      final rawLogs = map['logs'];
      return NativeMonitorStatus(
        running: map['running'] as bool? ?? false,
        lastFixAt: fixMs is num
            ? DateTime.fromMillisecondsSinceEpoch(fixMs.toInt())
            : null,
        lastDistance: dist is num ? dist.toDouble() : null,
        lastLocationName: map['lastLocationName'] as String?,
        lastProvider: map['lastProvider'] as String?,
        logs: rawLogs is List
            ? rawLogs.map((e) => e.toString()).toList()
            : const [],
      );
    } catch (e) {
      debugPrint('NativeMonitorService.getStatus error: $e');
      return const NativeMonitorStatus();
    }
  }

  static Future<void> clearLogs() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('clearLogs');
    } catch (_) {}
  }

  static Future<void> cancelNativeAlarms() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('cancelNativeAlarms');
    } catch (_) {}
  }
}
