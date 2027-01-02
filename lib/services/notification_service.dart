import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';
import '../utils/formatters.dart';
import 'egypt_holidays.dart';
import 'storage_service.dart';

const String kConfirmPunchActionId = 'CONFIRM_PUNCH';
const String kSnooze5ActionId = 'SNOOZE_5';

const String _kNormalChannelId = 'basma_normal_channel';
const String _kAlarmChannelId = 'basma_alarm_channel';
const int _kPrimaryNotificationId = 9001;
const int _kRepeatBaseId = 9100;
const int _kSafetyCheckNotificationId = 9250;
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
    String alarmToneMode = 'alarm',
  }) {
    final usage = switch (alarmToneMode) {
      'ringtone' => AudioAttributesUsage.notificationRingtone,
      'notification' => AudioAttributesUsage.notification,
      _ => AudioAttributesUsage.alarm,
    };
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
      audioAttributesUsage: isAlarm ? usage : AudioAttributesUsage.notification,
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

  /// يلغي الإشعار الرئيسي وكل التذكيرات المتكررة المجدولة وتذكير الأمان.
  static Future<void> cancelAllReminders() async {
    try {
      await _plugin.cancel(id: _kPrimaryNotificationId);
      await _plugin.cancel(id: _kSafetyCheckNotificationId);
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

  static const int _kPreShiftBaseId = 9300;
  static const int _kMaxPreShiftSlots = 21;

  /// يحسب مواعيد التذكير قبل بداية الوردية خلال الأيام القادمة (يحترم التقويم والإجازات الرسمية).
  static List<({DateTime remindAt, DateTime shiftStart, ShiftWindow shift})>
  computeUpcomingPreShiftTimes({
    required AppSettings settings,
    DateTime? nowOverride,
    int daysAhead = 7,
  }) {
    final now = nowOverride ?? DateTime.now();
    final schedule = settings.globalSchedule;
    final offset = Duration(
      minutes: settings.preShiftReminderMinutes.clamp(1, 120),
    );
    final allShifts = schedule.getShifts();
    final out = <({DateTime remindAt, DateTime shiftStart, ShiftWindow shift})>[];

    for (var d = 0; d < daysAhead; d++) {
      final date = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      if (settings.skipEgyptianHolidays && EgyptHolidays.isHoliday(date)) {
        continue;
      }

      final assign = schedule.assignmentForDate(date);
      List<ShiftWindow> dayShifts;
      if (assign != null) {
        if (assign.isDayOff) continue;
        final matched = allShifts
            .where((s) => s.index == assign.shiftIndex)
            .toList();
        dayShifts = matched;
      } else if (schedule.workingDays.contains(date.weekday)) {
        dayShifts = schedule.getActiveShifts();
      } else {
        continue;
      }

      for (final sh in dayShifts) {
        final shiftStart = DateTime(
          date.year,
          date.month,
          date.day,
          sh.startHour,
          sh.startMinute,
        );
        final remindAt = shiftStart.subtract(offset);
        if (remindAt.isAfter(now)) {
          out.add((remindAt: remindAt, shiftStart: shiftStart, shift: sh));
        }
      }
    }

    out.sort((a, b) => a.remindAt.compareTo(b.remindAt));
    return out.length > _kMaxPreShiftSlots
        ? out.sublist(0, _kMaxPreShiftSlots)
        : out;
  }

  static Future<void> cancelPreShiftReminders() async {
    try {
      for (var i = 0; i < _kMaxPreShiftSlots; i++) {
        await _plugin.cancel(id: _kPreShiftBaseId + i);
      }
    } catch (_) {}
  }

  /// يجدول إشعاراً قبل بداية كل وردية خلال الأيام الـ 7 القادمة بـ 5 أو 10 دقائق أو حسب اختيار المستخدم.
  static Future<void> schedulePreShiftReminders({
    required AppSettings settings,
  }) async {
    await initialize();
    await cancelPreShiftReminders();
    if (!settings.isMonitoringActive || !settings.preShiftReminderEnabled) {
      return;
    }

    final isEn = settings.isEnglish;
    final mins = settings.preShiftReminderMinutes.clamp(1, 120);
    final upcoming = computeUpcomingPreShiftTimes(settings: settings);
    if (upcoming.isEmpty) return;

    final details = _buildDetails(
      isAlarm: false,
      enableSound: settings.enableSound,
      enableVibration: settings.enableVibration,
      isEn: isEn,
      alarmToneMode: settings.alarmToneMode,
    );

    for (var i = 0; i < upcoming.length; i++) {
      final item = upcoming[i];
      final shiftName = item.shift.shortName(isEn: isEn);
      final startTimeStr = formatTime12(item.shiftStart, isEn: isEn);
      final title = isEn
          ? '⏰ $mins min until punch-in ($shiftName)'
          : '⏰ باقي $mins دقيقة على موعد البصمة ($shiftName)';
      final body = isEn
          ? 'Your shift starts at $startTimeStr — get ready to punch in.'
          : 'بداية الوردية الساعة $startTimeStr — استعد لتسجيل بصمة الحضور.';
      final scheduled = tz.TZDateTime.from(item.remindAt, tz.local);

      try {
        await _plugin.zonedSchedule(
          id: _kPreShiftBaseId + i,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          title: title,
          body: body,
        );
      } catch (_) {
        try {
          await _plugin.zonedSchedule(
            id: _kPreShiftBaseId + i,
            scheduledDate: scheduled,
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: title,
            body: body,
          );
        } catch (_) {}
      }
    }
  }

  // --- تذكيرات ذكية جديدة في v1.4.0 ---
  static const int _kShiftChangeBaseId = 9400;
  static const int _kMaxShiftChangeSlots = 10;
  static const int _kCommuteBaseId = 9450;
  static const int _kMaxCommuteSlots = 14;
  static const int _kForgotCheckoutNotificationId = 9500;

  /// يحسب تنبيهات «الليلة قبل تغيير الوردية» من جدول التقويم.
  static List<({DateTime remindAt, DateTime shiftStart, ShiftWindow shift})>
  computeShiftChangeReminders({
    required AppSettings settings,
    DateTime? nowOverride,
    int daysAhead = 60,
  }) {
    final now = nowOverride ?? DateTime.now();
    final schedule = settings.globalSchedule;
    final allShifts = schedule.getShifts();
    final out = <({DateTime remindAt, DateTime shiftStart, ShiftWindow shift})>[];

    if (schedule.calendarAssignments.isEmpty ||
        schedule.shiftSystem == ShiftSystem.fixed) {
      return out;
    }

    int? prevShiftIndex;
    for (var d = 0; d <= daysAhead; d++) {
      final date = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final assign = schedule.assignmentForDate(date);
      final curIdx = (assign != null && !assign.isDayOff)
          ? assign.shiftIndex
          : null;
      if (d > 0 && curIdx != null && prevShiftIndex != null && curIdx != prevShiftIndex) {
        final matched = allShifts.where((s) => s.index == curIdx).toList();
        if (matched.isNotEmpty) {
          final sh = matched.first;
          final shiftStart = DateTime(
            date.year,
            date.month,
            date.day,
            sh.startHour,
            sh.startMinute,
          );
          final prevDay = date.subtract(const Duration(days: 1));
          final remindAt = DateTime(
            prevDay.year,
            prevDay.month,
            prevDay.day,
            settings.shiftChangeReminderHour.clamp(12, 23),
            0,
          );
          if (remindAt.isAfter(now)) {
            out.add((remindAt: remindAt, shiftStart: shiftStart, shift: sh));
          }
        }
      }
      prevShiftIndex = curIdx;
    }
    return out.length > _kMaxShiftChangeSlots
        ? out.sublist(0, _kMaxShiftChangeSlots)
        : out;
  }

  /// يحسب مواعيد تذكير «امتى أتحرك؟» حسب مدة المشوار المعتادة قبل بداية الشفت.
  static List<({DateTime remindAt, DateTime shiftStart, ShiftWindow shift})>
  computeCommuteReminders({
    required AppSettings settings,
    DateTime? nowOverride,
    int daysAhead = 7,
  }) {
    final now = nowOverride ?? DateTime.now();
    final schedule = settings.globalSchedule;
    final offset = Duration(minutes: settings.commuteMinutes.clamp(5, 180));
    final allShifts = schedule.getShifts();
    final out = <({DateTime remindAt, DateTime shiftStart, ShiftWindow shift})>[];

    for (var d = 0; d < daysAhead; d++) {
      final date = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      if (settings.skipEgyptianHolidays && EgyptHolidays.isHoliday(date)) {
        continue;
      }
      final assign = schedule.assignmentForDate(date);
      List<ShiftWindow> dayShifts;
      if (assign != null) {
        if (assign.isDayOff) continue;
        dayShifts = allShifts.where((s) => s.index == assign.shiftIndex).toList();
      } else if (schedule.workingDays.contains(date.weekday)) {
        dayShifts = schedule.getActiveShifts();
      } else {
        continue;
      }

      for (final sh in dayShifts) {
        final shiftStart = DateTime(
          date.year,
          date.month,
          date.day,
          sh.startHour,
          sh.startMinute,
        );
        final remindAt = shiftStart.subtract(offset);
        if (remindAt.isAfter(now)) {
          out.add((remindAt: remindAt, shiftStart: shiftStart, shift: sh));
        }
      }
    }
    out.sort((a, b) => a.remindAt.compareTo(b.remindAt));
    return out.length > _kMaxCommuteSlots
        ? out.sublist(0, _kMaxCommuteSlots)
        : out;
  }

  static Future<void> _scheduleSafe({
    required int id,
    required DateTime when,
    required NotificationDetails details,
    required String title,
    required String body,
  }) async {
    final scheduled = tz.TZDateTime.from(when, tz.local);
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: title,
        body: body,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
        );
      } catch (_) {}
    }
  }

  static Future<void> cancelSmartReminders() async {
    try {
      for (var i = 0; i < _kMaxShiftChangeSlots; i++) {
        await _plugin.cancel(id: _kShiftChangeBaseId + i);
      }
      for (var i = 0; i < _kMaxCommuteSlots; i++) {
        await _plugin.cancel(id: _kCommuteBaseId + i);
      }
      await _plugin.cancel(id: _kForgotCheckoutNotificationId);
    } catch (_) {}
  }

  /// يجدول كل التنبيهات الذكية معاً: تغيير الوردية + «امتى أتحرك؟» + نسيان بصمة الانصراف.
  static Future<void> scheduleSmartReminders({
    required AppSettings settings,
    required List<AttendanceRecord> records,
  }) async {
    await initialize();
    await cancelSmartReminders();
    if (!settings.isMonitoringActive) return;

    final isEn = settings.isEnglish;
    final details = _buildDetails(
      isAlarm: false,
      enableSound: settings.enableSound,
      enableVibration: settings.enableVibration,
      isEn: isEn,
      alarmToneMode: settings.alarmToneMode,
    );

    // 1) تنبيه الليلة قبل تغيير الوردية
    if (settings.shiftChangeReminderEnabled) {
      final changes = computeShiftChangeReminders(settings: settings);
      for (var i = 0; i < changes.length; i++) {
        final item = changes[i];
        final name = item.shift.shortName(isEn: isEn);
        final startTime = formatTime12(item.shiftStart, isEn: isEn);
        await _scheduleSafe(
          id: _kShiftChangeBaseId + i,
          when: item.remindAt,
          details: details,
          title: isEn
              ? '🔄 Shift Change Tomorrow: $name'
              : '🔄 بكرة تغيير الوردية: $name',
          body: isEn
              ? 'Your new shift ($name) starts tomorrow at $startTime.'
              : 'تبدأ ورديتك الجديدة ($name) غداً الساعة $startTime — بالتوفيق!',
        );
      }
    }

    // 2) تذكير «امتى أتحرك؟»
    if (settings.commuteReminderEnabled) {
      final mins = settings.commuteMinutes.clamp(5, 180);
      final items = computeCommuteReminders(settings: settings);
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final name = item.shift.shortName(isEn: isEn);
        final startTime = formatTime12(item.shiftStart, isEn: isEn);
        await _scheduleSafe(
          id: _kCommuteBaseId + i,
          when: item.remindAt,
          details: details,
          title: isEn
              ? '🚗 Time to leave for work ($name)'
              : '🚗 وقت التحرك للشغل ($name)',
          body: isEn
              ? 'Leave now (~${mins}m commute) to reach work before $startTime.'
              : 'اتحرك دلوقتي (مشوارك ~$mins د) عشان توصل قبل بداية الشفت $startTime.',
        );
      }
    }

    // 3) تنبيه نسيان بصمة الانصراف اليوم
    if (settings.forgotCheckoutReminderEnabled) {
      final now = DateTime.now();
      final todayRecs = records
          .where((r) => isSameDay(r.triggeredAt, now) && !r.isSimulated)
          .toList();
      final hasEnter = todayRecs.any(
        (r) => r.eventType == AttendanceEventType.enter,
      );
      final hasExit = todayRecs.any(
        (r) => r.eventType == AttendanceEventType.exit,
      );
      final shift = settings.globalSchedule.currentShiftAt(now);
      if (hasEnter && !hasExit && shift != null) {
        final start = DateTime(
          now.year,
          now.month,
          now.day,
          shift.startHour,
          shift.startMinute,
        );
        var shiftEnd = start.add(Duration(minutes: shift.durationMinutes));
        if (now.isBefore(start) && shift.crossesMidnight) {
          shiftEnd = shiftEnd.subtract(const Duration(days: 1));
        }
        final delay = Duration(
          minutes: settings.forgotCheckoutDelayMinutes.clamp(5, 180),
        );
        final fireAt = shiftEnd.add(delay);
        if (fireAt.isAfter(now)) {
          await _scheduleSafe(
            id: _kForgotCheckoutNotificationId,
            when: fireAt,
            details: details,
            title: isEn
                ? '⚠️ Did you forget to punch out?'
                : '⚠️ هل نسيت بصمة الانصراف؟',
            body: isEn
                ? 'Your shift ended and no check-out punch was logged today.'
                : 'الشفت خلص النهاردة ولسه مسجلتش بصمة انصراف!',
          );
        }
      }
    }
  }
}
