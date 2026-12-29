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
      final todayAssign = settings.globalSchedule.assignmentForDate(now);
      final isDayOffToday = todayAssign?.isDayOff ?? false;
      final shift = settings.globalSchedule.currentShiftAt(now);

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
    } catch (e) {
      debugPrint('WidgetService.syncState error: $e');
    }
  }
}
