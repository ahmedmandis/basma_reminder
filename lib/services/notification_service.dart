import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';
import 'storage_service.dart';

const String kConfirmPunchActionId = 'CONFIRM_PUNCH';
const String kSnooze5ActionId = 'SNOOZE_5';

const String _kNormalChannelId = 'basma_normal_channel';
const String _kAlarmChannelId = 'basma_alarm_channel';
const int _kPrimaryNotificationId = 9001;
const int _kRepeatBaseId = 9100;
const int _kMaxScheduledRepeats = 12;

/// معالج استجابة الإشعار في الخلفية عند الضغط على «تمت البصمة» أو «غفوة».
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
  } catch (_) {}
  await NotificationService.handleActionFromIsolate(response);
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  /// دالة يستمع إليها التطبيق (عندما يكون مفتوحاً) عند الضغط على إجراء في الإشعار.
  static Future<void> Function(String actionId, Map<String, dynamic> payload)?
  onForegroundAction;

  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      tz_data.initializeTimeZones();
    } catch (_) {}

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    final darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestSoundPermission: false,
      requestBadgePermission: false,
      notificationCategories: [
        DarwinNotificationCategory(
          'basma_reminder_category',
          actions: [
            DarwinNotificationAction.plain(
              kConfirmPunchActionId,
              'تمت البصمة / Confirm ✓',
              options: {DarwinNotificationActionOption.foreground},
            ),
            DarwinNotificationAction.plain(
              kSnooze5ActionId,
              'غفوة / Snooze 5m',
            ),
          ],
        ),
      ],
    );

    final initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) async {
        final payload = _decodePayload(response.payload);
        final actionId = response.actionId ?? '';
        if (onForegroundAction != null) {
          await onForegroundAction!(actionId, payload);
        } else {
          await handleActionFromIsolate(response);
        }
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    await _createAndroidChannels();
    _initialized = true;
  }

  static Future<void> _createAndroidChannels() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return;

    try {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _kNormalChannelId,
          'تنبيهات البصمة العادية / Punch Reminders',
          description: 'Single alert when entering or leaving work radius',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    } catch (_) {}

    try {
      await androidPlugin.createNotificationChannel(
        AndroidNotificationChannel(
          _kAlarmChannelId,
          'منبه البصمة المتكرر / Repeating Punch Alarm',
          description: 'Repeating alarm until attendance punch is confirmed',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          vibrationPattern: Int64List.fromList([0, 600, 300, 600, 300, 900]),
        ),
      );
    } catch (_) {
      try {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            _kAlarmChannelId,
            'منبه البصمة المتكرر / Repeating Punch Alarm',
            description: 'Repeating alarm until attendance punch is confirmed',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
      } catch (_) {}
    }
  }

  /// يطلب صلاحية الإشعارات والمنبهات الدقيقة على أندرويد وiOS.
  static Future<void> requestPermissions() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await androidPlugin?.requestNotificationsPermission();
    } catch (_) {}
    try {
      await androidPlugin?.requestExactAlarmsPermission();
    } catch (_) {}

    final iosPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    try {
      await iosPlugin?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {}
  }

  /// يطلق التنبيه (عادي أو منبه متكرر) بلغة التطبيق الحالية مع أزرار التأكيد والغفوة.
  static Future<void> showPunchReminder({
    required PendingReminder reminder,
    required AppSettings settings,
    required int maxRepeats,
  }) async {
    await initialize();
    await cancelAllReminders();

    final isEn = settings.isEnglish;
    final isAlarm = reminder.alertMode == AlertMode.repeatingAlarm;
    final isEnter = reminder.eventType == AttendanceEventType.enter;

    final title = isEn
        ? (isEnter
              ? '⏰ Punch In — ${reminder.locationName}'
              : '⏰ Punch Out — ${reminder.locationName}')
        : (isEnter
              ? '⏰ بصمة الحضور — ${reminder.locationName}'
              : '⏰ بصمة الانصراف — ${reminder.locationName}');

    final prompt = reminder.eventType.actionPrompt(isEn: isEn);
    final body = isEn
        ? (isAlarm
              ? '$prompt! Repeats every ${reminder.repeatIntervalMinutes} min until confirmed.'
              : '$prompt before leaving your work zone.')
        : (isAlarm
              ? '$prompt! سيتكرر التنبيه كل ${reminder.repeatIntervalMinutes} د حتى تؤكد البصمة.'
              : '$prompt قبل الابتعاد عن نطاق العمل.');

    final payloadJson = jsonEncode({
      'recordId': reminder.recordId,
      'locationId': reminder.locationId,
      'locationName': reminder.locationName,
      'eventType': reminder.eventType.toJson(),
      'alertMode': reminder.alertMode.toJson(),
      'repeatIntervalMinutes': reminder.repeatIntervalMinutes,
    });

    final details = _buildDetails(
      isAlarm: isAlarm,
      enableSound: settings.enableSound,
      enableVibration: settings.enableVibration,
      isEn: isEn,
    );

    try {
      await _plugin.show(
        id: _kPrimaryNotificationId,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payloadJson,
      );
    } catch (_) {
      // احتياطي إذا رفض النظام fullScreenIntent أو FLAG_INSISTENT على أندرويد 14–17.
      final fallback = _buildDetails(
        isAlarm: false,
        enableSound: settings.enableSound,
        enableVibration: settings.enableVibration,
        isEn: isEn,
      );
      await _plugin.show(
        id: _kPrimaryNotificationId,
        title: title,
        body: body,
        notificationDetails: fallback,
        payload: payloadJson,
      );
    }

    if (isAlarm) {
      await _scheduleRepeats(
        reminder: reminder,
        title: title,
        baseBody: prompt,
        payloadJson: payloadJson,
        details: details,
        maxRepeats: maxRepeats.clamp(1, _kMaxScheduledRepeats),
        isEn: isEn,
      );
    }
  }

  static Future<void> _scheduleRepeats({
    required PendingReminder reminder,
    required String title,
    required String baseBody,
    required String payloadJson,
    required NotificationDetails details,
    required int maxRepeats,
    required bool isEn,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    final interval = Duration(
      minutes: reminder.repeatIntervalMinutes.clamp(1, 30),
    );

    for (var i = 1; i <= maxRepeats; i++) {
      final scheduledTime = now.add(interval * i);
      final repeatTitle = isEn ? '$title (Reminder $i)' : '$title (تذكير $i)';
      final repeatBody = isEn
          ? 'Still unconfirmed! $baseBody and tap "Confirm".'
          : 'لسه ما أكدتش البصمة! $baseBody واضغط «تمت البصمة».';
      try {
        await _plugin.zonedSchedule(
          id: _kRepeatBaseId + i,
          scheduledDate: scheduledTime,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          title: repeatTitle,
          body: repeatBody,
          payload: payloadJson,
        );
      } catch (_) {
        try {
          await _plugin.zonedSchedule(
            id: _kRepeatBaseId + i,
            scheduledDate: scheduledTime,
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: repeatTitle,
            body: repeatBody,
            payload: payloadJson,
          );
        } catch (_) {}
      }
    }
  }

  /// جدولة غفوة لمدة 5 دقائق ثم إعادة إطلاق التنبيه.
  static Future<void> snoozeReminder({
    required PendingReminder reminder,
    required AppSettings settings,
    Duration duration = const Duration(minutes: 5),
  }) async {
    await initialize();
    await cancelAllReminders();

    final isEn = settings.isEnglish;
    final isAlarm = reminder.alertMode == AlertMode.repeatingAlarm;
    final isEnter = reminder.eventType == AttendanceEventType.enter;
    final details = _buildDetails(
      isAlarm: isAlarm,
      enableSound: settings.enableSound,
      enableVibration: settings.enableVibration,
      isEn: isEn,
    );
    final payloadJson = jsonEncode({
      'recordId': reminder.recordId,
      'locationId': reminder.locationId,
      'locationName': reminder.locationName,
      'eventType': reminder.eventType.toJson(),
      'alertMode': reminder.alertMode.toJson(),
      'repeatIntervalMinutes': reminder.repeatIntervalMinutes,
    });

    final title = isEn
        ? (isEnter
              ? '⏰ Punch In Reminder — ${reminder.locationName}'
              : '⏰ Punch Out Reminder — ${reminder.locationName}')
        : (isEnter
              ? '⏰ تذكير بصمة الحضور — ${reminder.locationName}'
              : '⏰ تذكير بصمة الانصراف — ${reminder.locationName}');
    final body = isEn
        ? 'Snooze ended! ${reminder.eventType.actionPrompt(isEn: true)}.'
        : 'انتهت مدة الغفوة! ${reminder.eventType.actionPrompt(isEn: false)}.';
    final scheduled = tz.TZDateTime.now(tz.local).add(duration);

    try {
      await _plugin.zonedSchedule(
        id: _kPrimaryNotificationId,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: title,
        body: body,
        payload: payloadJson,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: _kPrimaryNotificationId,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
          payload: payloadJson,
        );
      } catch (_) {}
    }
  }

  static NotificationDetails _buildDetails({
    required bool isAlarm,
    required bool enableSound,
    required bool enableVibration,
    required bool isEn,
  }) {
    final android = AndroidNotificationDetails(
      isAlarm ? _kAlarmChannelId : _kNormalChannelId,
      isAlarm
          ? 'منبه البصمة المتكرر / Repeating Punch Alarm'
          : 'تنبيهات البصمة العادية / Punch Reminders',
      channelDescription: isAlarm
          ? 'Repeating alarm until attendance punch is confirmed'
          : 'Single alert when entering or leaving work radius',
      importance: isAlarm ? Importance.max : Importance.high,
      priority: isAlarm ? Priority.max : Priority.high,
      category: isAlarm
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.reminder,
      playSound: enableSound,
      enableVibration: enableVibration,
      ongoing: isAlarm,
      autoCancel: !isAlarm,
      fullScreenIntent: isAlarm,
      audioAttributesUsage: isAlarm
          ? AudioAttributesUsage.alarm
          : AudioAttributesUsage.notification,
      additionalFlags: isAlarm ? Int32List.fromList([4]) : null,
      actions: [
        AndroidNotificationAction(
          kConfirmPunchActionId,
          isEn ? 'Confirm ✓' : 'تمت البصمة ✓',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          kSnooze5ActionId,
          isEn ? 'Snooze 5m' : 'غفوة 5 دقائق',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );

    final ios = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: enableSound,
      presentBanner: true,
      categoryIdentifier: 'basma_reminder_category',
      interruptionLevel: isAlarm
          ? InterruptionLevel.timeSensitive
          : InterruptionLevel.active,
    );

    return NotificationDetails(android: android, iOS: ios);
  }

  /// يلغي الإشعار الرئيسي وكل التذكيرات المتكررة المجدولة.
  static Future<void> cancelAllReminders() async {
    try {
      await _plugin.cancel(id: _kPrimaryNotificationId);
      for (var i = 1; i <= _kMaxScheduledRepeats; i++) {
        await _plugin.cancel(id: _kRepeatBaseId + i);
      }
    } catch (_) {}
  }

  /// اختبار المنبه بعد 10 ثوانٍ للتأكد من أن الهاتف لا يكتمه والشاشة مغلقة.
  static Future<void> scheduleTestAlarm10s({
    required AppSettings settings,
  }) async {
    await initialize();
    final isEn = settings.isEnglish;
    final details = _buildDetails(
      isAlarm: true,
      enableSound: settings.enableSound,
      enableVibration: settings.enableVibration,
      isEn: isEn,
    );
    final scheduled = tz.TZDateTime.now(
      tz.local,
    ).add(const Duration(seconds: 10));
    final title = isEn
        ? '⏰ Basmati Test Alarm (10s)'
        : '⏰ اختبار منبه بصمتي (10 ثواني)';
    final body = isEn
        ? 'If you hear this with your screen locked, alarms work properly ✓'
        : 'لو سمعت الصوت ده والشاشة مقفولة، يبقى المنبه شغال بنجاح ✓';
    try {
      await _plugin.zonedSchedule(
        id: 9900,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: title,
        body: body,
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        id: 9900,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    }
  }

  /// يتعامل مع ضغطات الإشعارات حتى لو كان التطبيق مغلقاً بالكامل.
  static Future<void> handleActionFromIsolate(
    NotificationResponse response,
  ) async {
    final payload = _decodePayload(response.payload);
    final recordId = payload['recordId'] as String?;
    final storage = await StorageService.create();

    if (response.actionId == kConfirmPunchActionId) {
      await cancelAllReminders();
      if (recordId != null && recordId.isNotEmpty) {
        final records = storage.loadRecords();
        final idx = records.indexWhere((r) => r.id == recordId);
        if (idx >= 0) {
          records[idx] = records[idx].copyWith(
            status: AttendanceStatus.confirmed,
            confirmedAt: DateTime.now(),
          );
          await storage.saveRecords(records);
        }
      }
      await storage.savePendingReminder(null);
    } else if (response.actionId == kSnooze5ActionId) {
      final pending = storage.loadPendingReminder();
      if (pending != null) {
        final snoozed = pending.copyWith(
          snoozedUntil: DateTime.now().add(const Duration(minutes: 5)),
        );
        await storage.savePendingReminder(snoozed);
        await snoozeReminder(
          reminder: snoozed,
          settings: storage.loadSettings(),
        );
      }
    }
  }

  static Map<String, dynamic> _decodePayload(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }
}
