import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:home_widget/home_widget.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../utils/formatters.dart';
import 'notification_service.dart';
import 'storage_service.dart';

const String kAndroidWidgetProviderName = 'BasmatiWidgetProvider';
const String kWidgetActionConfirm = 'confirm';
const String kWidgetActionDayOff = 'dayoff';

/// ملخص تقدم الوردية والوقت المتبقي للعرض في ويدجت الشاشة الرئيسية.
class WidgetShiftProgress {
  final String daysInfo;
  final String timeLeft;
  final int progressPercent; // 0..100 أو -1 لإخفاء الشريط
  final ShiftAssignment? activeRange;
  final ShiftAssignment? upcomingRange;
  final ShiftWindow? activeWindow;
  final bool isDayOffToday;

  const WidgetShiftProgress({
    required this.daysInfo,
    required this.timeLeft,
    required this.progressPercent,
    required this.activeRange,
    required this.upcomingRange,
    required this.activeWindow,
    required this.isDayOffToday,
  });
}

/// معالج أزرار الويدجت من الشاشة الرئيسية حتى لو كان التطبيق مغلقاً بالكامل.
@pragma('vm:entry-point')
Future<void> basmatiWidgetBackgroundCallback(Uri? uri) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
  } catch (_) {}
  try {
    final host = uri?.host ?? uri?.path.replaceAll('/', '') ?? '';
    final storage = await StorageService.create();
    final settings = storage.loadSettings();
    final locations = storage.loadLocations();
    var records = storage.loadRecords();
    var pending = storage.loadPendingReminder();
    final now = DateTime.now();

    if (host == kWidgetActionConfirm) {
      await NotificationService.cancelAllReminders();
      if (pending != null) {
        final idx = records.indexWhere((r) => r.id == pending!.recordId);
        if (idx >= 0) {
          records[idx] = records[idx].copyWith(
            status: AttendanceStatus.confirmed,
            confirmedAt: now,
          );
          await storage.saveRecords(records);
        }
        pending = null;
        await storage.savePendingReminder(null);
      } else {
        // بصمة سريعة من الويدجت عند عدم وجود تذكير معلّق.
        final loc = locations.isNotEmpty ? locations.first : null;
        final todayEnterExists = records.any(
          (r) =>
              isSameDay(r.triggeredAt, now) &&
              !r.isSimulated &&
              r.eventType == AttendanceEventType.enter,
        );
        final eventType = todayEnterExists
            ? AttendanceEventType.exit
            : AttendanceEventType.enter;
        final rec = AttendanceRecord(
          id: const Uuid().v4(),
          locationId: loc?.id ?? 'widget',
          locationName: loc?.name ?? (settings.isEnglish ? 'Widget' : 'الويدجت'),
          eventType: eventType,
          triggeredAt: now,
          confirmedAt: now,
          status: AttendanceStatus.confirmed,
          note: settings.isEnglish ? 'From Home Widget' : 'من الويدجت',
        );
        records = [rec, ...records];
        await storage.saveRecords(records);
      }
    } else if (host == kWidgetActionDayOff) {
      await NotificationService.cancelAllReminders();
      await storage.savePendingReminder(null);
      final today = DateTime(now.year, now.month, now.day);
      final existing = settings.globalSchedule.assignmentForDate(today);
      final list = [...settings.globalSchedule.calendarAssignments];
      if (existing != null && existing.isDayOff) {
        // إلغاء إجازة اليوم إذا ضُغط الزر مرة أخرى.
        list.removeWhere((a) => a.id == existing.id);
      } else {
        list.add(
          ShiftAssignment(
            id: const Uuid().v4(),
            startDate: today,
            endDate: today,
            shiftIndex: -1,
          ),
        );
      }
      final updatedSettings = settings.copyWith(
        globalSchedule: settings.globalSchedule.copyWith(
          calendarAssignments: list,
        ),
      );
      await storage.saveSettings(updatedSettings);
    }

    await WidgetService.syncState(
      settings: storage.loadSettings(),
      records: storage.loadRecords(),
      pending: storage.loadPendingReminder(),
    );
  } catch (e) {
    debugPrint('basmatiWidgetBackgroundCallback error: $e');
  }
}

/// مزامنة حالة التطبيق مع ويدجت الشاشة الرئيسية في أندرويد وiOS.
class WidgetService {
  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static String _formatArabicDays(int count) {
    if (count == 1) return 'يوم';
    if (count == 2) return 'يومين';
    if (count <= 10) return '$count أيام';
    return '$count يوم';
  }

  static String _formatDurationCompact(Duration duration, {required bool isEn}) {
    var totalMinutes = duration.inMinutes;
    if (duration.inSeconds > 0 && totalMinutes == 0) totalMinutes = 1;
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (isEn) {
      if (hours > 0 && mins > 0) return '${hours}h ${mins}m';
      if (hours > 0) return '${hours}h';
      return '${mins}m';
    }
    if (hours > 0 && mins > 0) return '$hours س $mins د';
    if (hours > 0) return '$hours س';
    return '$mins د';
  }

  /// يحسب: احنا في اليوم الكام، باقي كام يوم في الوردية، وباقي كام ساعة ويخلص الشفت.
  static WidgetShiftProgress computeShiftProgress({
    required WorkSchedule schedule,
    required bool isEn,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final activeRange = schedule.assignmentForDate(today);
    final isDayOffToday = activeRange?.isDayOff ?? false;
    final shift = schedule.currentShiftAt(now);

    // أقرب مدى قادم بعد اليوم في حال لم يوجد مدى حالي يغطي اليوم.
    ShiftAssignment? upcomingRange;
    if (activeRange == null) {
      for (final a in schedule.calendarAssignments) {
        if (a.normalizedStart.isAfter(today)) {
          if (upcomingRange == null ||
              a.normalizedStart.isBefore(upcomingRange.normalizedStart)) {
            upcomingRange = a;
          }
        }
      }
    }

    String daysInfo = '';
    int progressPercent = -1;

    if (activeRange != null) {
      final totalDays = activeRange.dayCount;
      final dayNum = today.difference(activeRange.normalizedStart).inDays + 1;
      final remaining = activeRange.normalizedEnd.difference(today).inDays;
      progressPercent = ((dayNum / totalDays) * 100).round().clamp(0, 100);

      if (totalDays == 1) {
        daysInfo = isDayOffToday
            ? (isEn ? 'Day Off (1 day)' : 'إجازة اليوم')
            : (isEn ? 'Day 1/1' : 'اليوم 1/1');
      } else {
        final prefix = isDayOffToday
            ? (isEn ? 'Off $dayNum/$totalDays' : 'إجازة $dayNum/$totalDays')
            : (isEn ? 'Day $dayNum/$totalDays' : 'اليوم $dayNum/$totalDays');
        final remText = remaining <= 0
            ? (isEn ? 'Last day' : 'آخر يوم')
            : (isEn
                  ? '${remaining}d left'
                  : 'باقي ${_formatArabicDays(remaining)}');
        daysInfo = '$prefix • $remText';
      }
    } else if (upcomingRange != null) {
      final daysUntil = upcomingRange.normalizedStart.difference(today).inDays;
      if (daysUntil == 1) {
        daysInfo = isEn ? 'Starts tomorrow' : 'الوردية القادمة غداً';
      } else {
        daysInfo = isEn
            ? 'Next shift in ${daysUntil}d'
            : 'القادمة بعد ${_formatArabicDays(daysUntil)}';
      }
    }

    String timeLeft = '';
    if (!isDayOffToday && shift != null) {
      final todayStart = DateTime(
        now.year,
        now.month,
        now.day,
        shift.startHour,
        shift.startMinute,
      );
      final todayEnd = todayStart.add(Duration(minutes: shift.durationMinutes));
      final prevStart = todayStart.subtract(const Duration(days: 1));
      final prevEnd = prevStart.add(Duration(minutes: shift.durationMinutes));

      if (!now.isBefore(prevStart) && now.isBefore(prevEnd)) {
        final rem = prevEnd.difference(now);
        final formatted = _formatDurationCompact(rem, isEn: isEn);
        timeLeft = isEn ? '$formatted left' : 'يخلص بعد $formatted';
        if (progressPercent < 0 && shift.durationMinutes > 0) {
          final elapsedMin = now.difference(prevStart).inMinutes;
          progressPercent = ((elapsedMin / shift.durationMinutes) * 100)
              .round()
              .clamp(0, 100);
        }
      } else if (!now.isBefore(todayStart) && now.isBefore(todayEnd)) {
        final rem = todayEnd.difference(now);
        final formatted = _formatDurationCompact(rem, isEn: isEn);
        timeLeft = isEn ? '$formatted left' : 'يخلص بعد $formatted';
        if (progressPercent < 0 && shift.durationMinutes > 0) {
          final elapsedMin = now.difference(todayStart).inMinutes;
          progressPercent = ((elapsedMin / shift.durationMinutes) * 100)
              .round()
              .clamp(0, 100);
        }
      } else if (now.isBefore(todayStart)) {
        final until = todayStart.difference(now);
        final formatted = _formatDurationCompact(until, isEn: isEn);
        timeLeft = isEn ? 'In $formatted' : 'يبدأ بعد $formatted';
      } else {
        timeLeft = isEn ? 'Shift ended' : 'انتهى الشفت';
      }
    }

    return WidgetShiftProgress(
      daysInfo: daysInfo,
      timeLeft: timeLeft,
      progressPercent: progressPercent,
      activeRange: activeRange,
      upcomingRange: upcomingRange,
      activeWindow: shift,
      isDayOffToday: isDayOffToday,
    );
  }

  static Future<void> initialize() async {
    if (!isSupported) return;
    try {
      await HomeWidget.registerInteractivityCallback(
        basmatiWidgetBackgroundCallback,
      );
    } catch (e) {
      debugPrint('WidgetService.initialize error: $e');
    }
  }

  static Future<void> syncState({
    required AppSettings settings,
    required List<AttendanceRecord> records,
    required PendingReminder? pending,
  }) async {
    if (!isSupported) return;
    try {
      final isEn = settings.isEnglish;
      final now = DateTime.now();
      final progress = computeShiftProgress(
        schedule: settings.globalSchedule,
        isEn: isEn,
        nowOverride: now,
      );
      final isDayOffToday = progress.isDayOffToday;
      final shift = progress.activeWindow;

      final todayRecords = records
          .where((r) => isSameDay(r.triggeredAt, now) && !r.isSimulated)
          .toList();
      final hasEnter = todayRecords.any(
        (r) => r.eventType == AttendanceEventType.enter,
      );
      final hasExit = todayRecords.any(
        (r) => r.eventType == AttendanceEventType.exit,
      );

      final title = isEn ? 'Basmati' : 'بصمتي';
      final shiftLabel = isDayOffToday
          ? (isEn ? 'Day Off Today' : 'إجازة اليوم')
          : (shift != null
                ? '${shift.shortName(isEn: isEn)} (${shift.timeRange(isEn: isEn)})'
                : (isEn ? 'Off-shift now' : 'خارج وقت الدوام'));

      String statusText;
      if (isDayOffToday) {
        statusText = isEn ? 'Alerts paused today' : 'التنبيهات متوقفة اليوم';
      } else if (pending != null) {
        statusText = pending.eventType.actionPrompt(isEn: isEn);
      } else if (hasEnter && hasExit) {
        statusText = isEn ? 'Checked in & out ✓' : 'تم الحضور والانصراف ✓';
      } else if (hasEnter) {
        statusText = isEn ? 'Punched in ✓' : 'تمت بصمة الحضور ✓';
      } else {
        statusText = isEn ? 'Waiting for punch' : 'بانتظار البصمة';
      }

      await HomeWidget.saveWidgetData<String>('title', title);
      await HomeWidget.saveWidgetData<String>('shift', shiftLabel);
      await HomeWidget.saveWidgetData<String>('status', statusText);
      await HomeWidget.saveWidgetData<String>('days_info', progress.daysInfo);
      await HomeWidget.saveWidgetData<String>('time_left', progress.timeLeft);
      await HomeWidget.saveWidgetData<String>(
        'progress_percent',
        '${progress.progressPercent}',
      );

      // بيانات خفيفة لتحديث الساعات والأيام تلقائياً من Kotlin عند تحديث الويدجت
      await HomeWidget.saveWidgetData<String>('meta_is_en', isEn ? '1' : '0');
      await HomeWidget.saveWidgetData<String>(
        'meta_is_day_off',
        isDayOffToday ? '1' : '0',
      );
      await HomeWidget.saveWidgetData<String>(
        'meta_range_start',
        progress.activeRange != null
            ? formatIsoDateKey(progress.activeRange!.normalizedStart)
            : '',
      );
      await HomeWidget.saveWidgetData<String>(
        'meta_range_end',
        progress.activeRange != null
            ? formatIsoDateKey(progress.activeRange!.normalizedEnd)
            : '',
      );
      await HomeWidget.saveWidgetData<String>(
        'meta_upcoming_start',
        progress.upcomingRange != null
            ? formatIsoDateKey(progress.upcomingRange!.normalizedStart)
            : '',
      );
      await HomeWidget.saveWidgetData<String>(
        'meta_window_start_min',
        shift != null ? '${shift.startMinutesOfDay}' : '',
      );
      await HomeWidget.saveWidgetData<String>(
        'meta_window_duration_min',
        shift != null ? '${shift.durationMinutes}' : '',
      );

      await HomeWidget.saveWidgetData<String>(
        'btn_confirm',
        isEn ? 'Punch ✓' : 'تمت البصمة ✓',
      );
      await HomeWidget.saveWidgetData<String>(
        'btn_dayoff',
        isDayOffToday
            ? (isEn ? 'Cancel Off' : 'إلغاء الإجازة')
            : (isEn ? 'Day Off' : 'إجازة اليوم'),
      );
      await HomeWidget.updateWidget(androidName: kAndroidWidgetProviderName);
      await HomeWidget.updateWidget(androidName: 'BasmatiMiniWidgetProvider');
    } catch (e) {
      debugPrint('WidgetService.syncState error: $e');
    }
  }
}
