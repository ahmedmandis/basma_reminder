import 'package:basma_reminder/main.dart';
import 'package:basma_reminder/models/models.dart';
import 'package:basma_reminder/services/ai_assistant_service.dart';
import 'package:basma_reminder/services/app_controller.dart';
import 'package:basma_reminder/services/backup_service.dart';
import 'package:basma_reminder/services/export_service.dart';
import 'package:basma_reminder/services/geofence_engine.dart';
import 'package:basma_reminder/services/notification_service.dart';
import 'package:basma_reminder/services/report_service.dart';
import 'package:basma_reminder/services/storage_service.dart';
import 'package:basma_reminder/services/widget_service.dart';
import 'package:basma_reminder/services/wifi_service.dart';
import 'package:basma_reminder/widgets/shift_calendar_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('GeofenceEngine', () {
    const workLat = 30.0444;
    const workLon = 31.2357;

    test('calculates distance near zero for identical coordinates', () {
      final d = GeofenceEngine.distanceMeters(
        lat1: workLat,
        lon1: workLon,
        lat2: workLat,
        lon2: workLon,
      );
      expect(d, lessThan(0.01));
    });

    test('detects enter transition inside 150m radius during shift', () {
      final settings = AppSettings.defaults();
      const loc = WorkLocation(
        id: 'hq',
        name: 'المقر الرئيسي',
        latitude: workLat,
        longitude: workLon,
        radiusMeters: 150,
      );

      final timestamp = DateTime(2026, 12, 27, 8, 10);
      final res = GeofenceEngine.evaluatePosition(
        locations: [loc],
        latitude: workLat + 0.0005,
        longitude: workLon,
        settings: settings,
        timestamp: timestamp,
      );

      expect(res.transitions.length, 1);
      expect(res.transitions.first.eventType, AttendanceEventType.enter);
      expect(res.transitions.first.shouldAlert, isTrue);
      expect(res.updatedLocations.first.currentlyInside, isTrue);
    });

    test('applies hysteresis to prevent GPS jitter flapping at edge', () {
      final settings = AppSettings.defaults().copyWith(hysteresisMeters: 25);
      const insideLoc = WorkLocation(
        id: 'hq',
        name: 'المقر الرئيسي',
        latitude: workLat,
        longitude: workLon,
        radiusMeters: 150,
        currentlyInside: true,
      );

      final timestamp = DateTime(2026, 12, 27, 17, 5);
      final jitterRes = GeofenceEngine.evaluatePosition(
        locations: [insideLoc],
        latitude: workLat + 0.00148,
        longitude: workLon,
        settings: settings,
        timestamp: timestamp,
      );
      expect(jitterRes.transitions, isEmpty);
      expect(jitterRes.updatedLocations.first.currentlyInside, isTrue);

      final exitRes = GeofenceEngine.evaluatePosition(
        locations: [insideLoc],
        latitude: workLat + 0.0020,
        longitude: workLon,
        settings: settings,
        timestamp: timestamp,
      );
      expect(exitRes.transitions.length, 1);
      expect(exitRes.transitions.first.eventType, AttendanceEventType.exit);
      expect(exitRes.transitions.first.shouldAlert, isTrue);
      expect(exitRes.updatedLocations.first.currentlyInside, isFalse);
    });

    test('suppresses alerts on weekend (Friday)', () {
      final settings = AppSettings.defaults();
      const loc = WorkLocation(
        id: 'hq',
        name: 'المقر الرئيسي',
        latitude: workLat,
        longitude: workLon,
        radiusMeters: 150,
      );

      final friday = DateTime(2026, 12, 25, 9, 0);
      final res = GeofenceEngine.evaluatePosition(
        locations: [loc],
        latitude: workLat,
        longitude: workLon,
        settings: settings,
        timestamp: friday,
      );

      expect(res.transitions.length, 1);
      expect(res.transitions.first.shouldAlert, isFalse);
    });
  });

  group('WorkSchedule & Shifts', () {
    test('handles fixed overnight shifts cleanly', () {
      const nightShift = WorkSchedule(
        workingDays: {DateTime.sunday},
        startHour: 22,
        startMinute: 0,
        endHour: 6,
        endMinute: 0,
        bufferMinutesBefore: 30,
        bufferMinutesAfter: 30,
      );

      expect(nightShift.isWithinSchedule(DateTime(2026, 12, 27, 22, 15)), isTrue);
      expect(nightShift.isWithinSchedule(DateTime(2026, 12, 28, 5, 45)), isTrue);
      expect(nightShift.isWithinSchedule(DateTime(2026, 12, 28, 12, 0)), isFalse);
    });

    test('calculates 3-shift 8h windows and detects active shift', () {
      const schedule = WorkSchedule(
        workingDays: {DateTime.sunday, DateTime.monday},
        startHour: 7,
        startMinute: 0,
        endHour: 15,
        endMinute: 0,
        bufferMinutesBefore: 30,
        bufferMinutesAfter: 30,
        shiftSystem: ShiftSystem.threeShifts8h,
        firstShiftStartHour: 7,
        firstShiftStartMinute: 0,
        activeShiftIndices: {2}, // الليلية فقط (23:00 -> 07:00)
      );

      final shifts = schedule.getShifts();
      expect(shifts.length, 3);
      expect(shifts[0].startHour, 7);
      expect(shifts[1].startHour, 15);
      expect(shifts[2].startHour, 23);
      expect(shifts[2].crossesMidnight, isTrue);

      // وقت الوردية الصباحية الاثنين 09:00 -> غير مسموح لأن الليلية فقط مفعّلة
      expect(schedule.isWithinSchedule(DateTime(2026, 12, 28, 9, 0)), isFalse);
      // الأحد 23:30 -> داخل الليلية
      expect(schedule.isWithinSchedule(DateTime(2026, 12, 27, 23, 30)), isTrue);
      // الإثنين 06:30 (تكملة ليلية الأحد) -> داخل الليلية
      expect(schedule.isWithinSchedule(DateTime(2026, 12, 28, 6, 30)), isTrue);
      expect(schedule.currentShiftAt(DateTime(2026, 12, 28, 6, 30))?.index, 2);
    });

    test('calculates 2-shift 12h windows cleanly', () {
      const schedule = WorkSchedule(
        workingDays: {
          DateTime.sunday,
          DateTime.monday,
          DateTime.tuesday,
          DateTime.wednesday,
          DateTime.thursday,
        },
        startHour: 8,
        startMinute: 0,
        endHour: 20,
        endMinute: 0,
        shiftSystem: ShiftSystem.twoShifts12h,
        firstShiftStartHour: 8,
        firstShiftStartMinute: 0,
        activeShiftIndices: {0, 1},
      );

      final shifts = schedule.getShifts();
      expect(shifts.length, 2);
      expect(shifts[0].startHour, 8);
      expect(shifts[0].endHour, 20);
      expect(shifts[1].startHour, 20);
      expect(shifts[1].endHour, 8);
      expect(shifts[1].crossesMidnight, isTrue);
      expect(schedule.currentShiftAt(DateTime(2026, 12, 27, 14, 0))?.index, 0);
      expect(schedule.currentShiftAt(DateTime(2026, 12, 27, 23, 0))?.index, 1);
    });

    test('applies calendar shift range and Day Off overrides', () {
      final schedule = WorkSchedule(
        workingDays: const {
          DateTime.sunday,
          DateTime.monday,
          DateTime.tuesday,
          DateTime.wednesday,
          DateTime.thursday,
        },
        startHour: 7,
        startMinute: 0,
        endHour: 15,
        endMinute: 0,
        bufferMinutesBefore: 30,
        bufferMinutesAfter: 30,
        shiftSystem: ShiftSystem.threeShifts8h,
        firstShiftStartHour: 7,
        firstShiftStartMinute: 0,
        activeShiftIndices: const {0}, // الافتراضي صباحية فقط
        calendarAssignments: [
          ShiftAssignment(
            id: 'r1',
            startDate: DateTime(2026, 12, 27),
            endDate: DateTime(2026, 12, 29),
            shiftIndex: 1, // مسائية (15:00 - 23:00)
          ),
          ShiftAssignment(
            id: 'r2',
            startDate: DateTime(2026, 12, 30),
            endDate: DateTime(2026, 12, 30),
            shiftIndex: -1, // إجازة
          ),
        ],
      );

      // 28 ديسمبر صباحاً -> خارج الوردية لأن التقويم يحدد مسائية!
      expect(schedule.isWithinSchedule(DateTime(2026, 12, 28, 9, 0)), isFalse);
      // 28 ديسمبر الساعة 17:00 -> داخل الوردية المسائية المحددة من التقويم!
      expect(schedule.isWithinSchedule(DateTime(2026, 12, 28, 17, 0)), isTrue);
      expect(schedule.currentShiftAt(DateTime(2026, 12, 28, 17, 0))?.index, 1);
      // 30 ديسمبر -> إجازة من التقويم!
      expect(schedule.isWithinSchedule(DateTime(2026, 12, 30, 10, 0)), isFalse);
    });
  });

  group('Polygon Geofence', () {
    test('detects enter and exit inside custom polygon boundary', () {
      const square = [
        GeoPoint(latitude: 30.0440, longitude: 31.2350),
        GeoPoint(latitude: 30.0440, longitude: 31.2360),
        GeoPoint(latitude: 30.0450, longitude: 31.2360),
        GeoPoint(latitude: 30.0450, longitude: 31.2350),
      ];

      expect(GeofenceEngine.polygonAreaSquareMeters(square), greaterThan(5000));
      final bounds = GeofenceEngine.boundingCircle(square);
      expect(bounds.radiusMeters, greaterThan(50));

      const polyLoc = WorkLocation(
        id: 'factory',
        name: 'المصنع',
        latitude: 30.0445,
        longitude: 31.2355,
        shape: GeofenceShape.polygon,
        polygonPoints: square,
      );

      final settings = AppSettings.defaults();
      final shiftTime = DateTime(2026, 12, 27, 8, 15);

      // نقطة داخل المضلع -> دخول!
      final enterRes = GeofenceEngine.evaluatePosition(
        locations: [polyLoc],
        latitude: 30.0445,
        longitude: 31.2355,
        settings: settings,
        timestamp: shiftTime,
      );
      expect(enterRes.transitions.length, 1);
      expect(enterRes.transitions.first.eventType, AttendanceEventType.enter);
      expect(enterRes.transitions.first.shouldAlert, isTrue);

      // نقطة خارج المضلع بـ ~110 متر -> خروج!
      final exitRes = GeofenceEngine.evaluatePosition(
        locations: enterRes.updatedLocations,
        latitude: 30.0460,
        longitude: 31.2355,
        settings: settings,
        timestamp: shiftTime,
      );
      expect(exitRes.transitions.length, 1);
      expect(exitRes.transitions.first.eventType, AttendanceEventType.exit);
      expect(exitRes.updatedLocations.first.currentlyInside, isFalse);
    });
  });

  group('ExportService', () {
    test('produces UTF-8 BOM Arabic CSV with escaped fields', () {
      final csv = ExportService.buildCsv([
        AttendanceRecord(
          id: '1',
          locationId: 'hq',
          locationName: 'المقر, الرئيسي',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2026, 12, 27, 8, 5),
          confirmedAt: DateTime(2026, 12, 27, 8, 7),
          status: AttendanceStatus.confirmed,
          distanceMeters: 80,
        ),
      ]);

      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains('التاريخ,الوقت,الموقع,نوع الحدث,الحالة'));
      expect(csv, contains('"المقر, الرئيسي"'));
      expect(csv, contains('حضور'));
      expect(csv, contains('تمت البصمة'));
    });

    test('produces English CSV headers when isEn is true', () {
      final csv = ExportService.buildCsv([
        AttendanceRecord(
          id: '1',
          locationId: 'hq',
          locationName: 'Main Office',
          eventType: AttendanceEventType.exit,
          triggeredAt: DateTime(2026, 12, 27, 17, 5),
          confirmedAt: DateTime(2026, 12, 27, 17, 6),
          status: AttendanceStatus.confirmed,
          distanceMeters: 160,
        ),
      ], isEn: true);

      expect(csv, contains('Date,Time,Location,Event,Status'));
      expect(csv, contains('Check-out'));
      expect(csv, contains('Confirmed'));
    });
  });

  group('AppController edit record time', () {
    test('updates punch triggeredAt, confirmedAt, and note', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final controller = AppController(storage);

      await controller.addManualPunch(eventType: AttendanceEventType.enter);
      expect(controller.records.length, 1);
      final id = controller.records.first.id;
      final newTime = DateTime(2026, 12, 27, 7, 45);

      await controller.updateRecord(
        recordId: id,
        triggeredAt: newTime,
        confirmedAt: newTime,
        note: 'Adjusted time',
      );

      expect(controller.records.first.triggeredAt, newTime);
      expect(controller.records.first.confirmedAt, newTime);
      expect(controller.records.first.note, 'Adjusted time');
    });
  });

  group('Widget & Storage smoke tests', () {
    testWidgets('renders Arabic RTL BasmaApp home screen', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final controller = AppController(storage);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const BasmaApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('بصمتي'), findsOneWidget);
      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('المواقع'), findsOneWidget);
      expect(find.text('السجل'), findsOneWidget);
      expect(find.text('الإعدادات'), findsOneWidget);
      expect(find.text('إجازة اليوم / إذن طارئ'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('لم تُضف موقع العمل بعد'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('لم تُضف موقع العمل بعد'), findsOneWidget);
    });

    testWidgets('renders English LTR BasmaApp when languageCode is en', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final controller = AppController(storage);
      await controller.updateSettings(
        controller.settings.copyWith(languageCode: 'en'),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const BasmaApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Basmati'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Locations'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Taking Today Off?'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No work location added yet'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No work location added yet'), findsOneWidget);
    });
  });

  group('v1.2.0 features', () {
    test('calculates late arrival minutes respecting grace period', () {
      final schedule = WorkSchedule.egyptDefault().copyWith(graceMinutes: 15);
      // الأحد 08:12 -> داخل فترة السماح (15 د) -> منتظم (0)
      expect(
        GeofenceEngine.calculateLateMinutes(
          schedule: schedule,
          timestamp: DateTime(2026, 12, 27, 8, 12),
        ),
        0,
      );
      // الأحد 08:25 -> متأخر 25 دقيقة
      expect(
        GeofenceEngine.calculateLateMinutes(
          schedule: schedule,
          timestamp: DateTime(2026, 12, 27, 8, 25),
        ),
        25,
      );
    });

    test('generates auto-rotation assignments cleanly', () {
      final list = ShiftCalendarWidget.buildRotationAssignments(
        startDate: DateTime(2026, 12, 1),
        totalDays: 8,
        pattern: [0, 0, 1, 1, 2, 2, -1, -1],
      );
      expect(list.length, 4);
      expect(list[0].shiftIndex, 0);
      expect(list[0].dayCount, 2);
      expect(list[3].isDayOff, isTrue);
      expect(list[3].dayCount, 2);
    });

    test('normalizes and matches workplace Wi-Fi SSID safely', () {
      expect(WifiService.normalizeSsid('<unknown ssid>'), isNull);
      expect(WifiService.normalizeSsid('"Office_WiFi"'), 'Office_WiFi');
      expect(WifiService.matches('"office_wifi"', 'Office_WiFi'), isTrue);
      expect(WifiService.matches('Home_Net', 'Office_WiFi'), isFalse);
    });

    test('round-trips full JSON backup cleanly', () {
      final settings = AppSettings.defaults().copyWith(
        appLockEnabled: true,
        appLockPin: '1234',
        languageCode: 'en',
      );
      final encoded = BackupService.encodeBackup(
        locations: const [
          WorkLocation(
            id: 'hq',
            name: 'HQ',
            latitude: 30.04,
            longitude: 31.23,
            wifiSsid: 'HQ_5G',
          ),
        ],
        records: [
          AttendanceRecord(
            id: 'r1',
            locationId: 'hq',
            locationName: 'HQ',
            eventType: AttendanceEventType.enter,
            triggeredAt: DateTime(2026, 12, 27, 8, 25),
            status: AttendanceStatus.confirmed,
            lateMinutes: 25,
          ),
        ],
        settings: settings,
      );
      final decoded = BackupData.fromJsonString(encoded);
      expect(decoded.locations.single.wifiSsid, 'HQ_5G');
      expect(decoded.records.single.lateMinutes, 25);
      expect(decoded.settings.appLockPin, '1234');
      expect(decoded.settings.languageCode, 'en');
    });

    test('toggles Day Off Today cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final controller = AppController(storage);
      expect(controller.isDayOffToday, isFalse);
      await controller.toggleDayOffToday();
      expect(controller.isDayOffToday, isTrue);
      await controller.toggleDayOffToday();
      expect(controller.isDayOffToday, isFalse);
    });
  });

  group('v1.2.1 notification reliability', () {
    test('stores timestamped diagnostics logs capped at 30 and clears', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();

      expect(storage.loadDiagLogs(), isEmpty);
      for (var i = 1; i <= 35; i++) {
        await storage.addDiagLog('event $i');
      }

      final logs = storage.loadDiagLogs();
      expect(logs.length, 30);
      expect(logs.first, contains('event 35'));
      expect(logs.last, contains('event 6'));
      expect(RegExp(r'^\[\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] ').hasMatch(logs.first), isTrue);

      await storage.clearDiagLogs();
      expect(storage.loadDiagLogs(), isEmpty);
    });

    test('persists highAccuracyBackgroundMode defaulting to true', () {
      final defaults = AppSettings.defaults();
      expect(defaults.highAccuracyBackgroundMode, isTrue);

      final legacy = AppSettings.fromMap({'languageCode': 'ar'});
      expect(legacy.highAccuracyBackgroundMode, isTrue);

      final disabled = defaults.copyWith(highAccuracyBackgroundMode: false);
      expect(
        AppSettings.fromMap(disabled.toMap()).highAccuracyBackgroundMode,
        isFalse,
      );
    });
  });

  group('v1.3.0 features & Smart AI', () {
    test('skips alerts on Egyptian official holidays when enabled', () {
      final settings = AppSettings.defaults().copyWith(
        skipEgyptianHolidays: true,
      );
      const loc = WorkLocation(
        id: 'hq',
        name: 'HQ',
        latitude: 30.0444,
        longitude: 31.2357,
      );
      // 25 يناير 2027 (ثورة 25 يناير وعيد الشرطة - يوم إثنين عادي)
      final jan25 = DateTime(2027, 1, 25, 8, 10);
      final decision = GeofenceEngine.shouldTriggerAlert(
        location: loc,
        eventType: AttendanceEventType.enter,
        settings: settings,
        timestamp: jan25,
      );
      expect(decision.shouldAlert, isFalse);
      expect(decision.reason, contains('إجازة رسمية'));
    });

    test('round-trips Shift Swap & v1.3.0 AppSettings fields', () {
      final swap = ShiftAssignment(
        id: 'sw1',
        startDate: DateTime(2026, 12, 31),
        endDate: DateTime(2026, 12, 31),
        shiftIndex: 1,
        isSwapped: true,
        swappedWith: 'Ahmed',
      );
      final parsedSwap = ShiftAssignment.fromMap(swap.toMap());
      expect(parsedSwap.isSwapped, isTrue);
      expect(parsedSwap.swappedWith, 'Ahmed');

      final settings = AppSettings.defaults().copyWith(
        skipEgyptianHolidays: false,
        smartBatterySaver: false,
        safetyCheckEnabled: true,
        safetyCheckMinutes: 25,
        alarmToneMode: 'ringtone',
        annualLeaveUsed: 4,
        casualLeaveUsed: 2,
      );
      final parsed = AppSettings.fromMap(settings.toMap());
      expect(parsed.skipEgyptianHolidays, isFalse);
      expect(parsed.smartBatterySaver, isFalse);
      expect(parsed.safetyCheckMinutes, 25);
      expect(parsed.alarmToneMode, 'ringtone');
      expect(parsed.annualLeaveUsed, 4);
      expect(parsed.casualLeaveUsed, 2);
    });

    test('AI Assistant computes insights and executes tomorrow leave', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final controller = AppController(storage);

      final reply = await AiAssistantService.answerQuery(
        'اعمل بكرة إجازة',
        controller,
      );
      expect(reply.actionExecuted, isTrue);
      expect(controller.settings.annualLeaveUsed, 1);

      final balReply = await AiAssistantService.answerQuery(
        'رصيد إجازاتي كام؟',
        controller,
      );
      expect(balReply.text, contains('20'));
    });

    test('computes upcoming pre-shift reminder times respecting offsets & holidays', () {
      final settings = AppSettings.defaults().copyWith(
        preShiftReminderEnabled: true,
        preShiftReminderMinutes: 5,
        skipEgyptianHolidays: true,
      );
      // 2027-01-24 (الأحد) الساعة 07:00 صباحاً -> دوام الأحد 08:00 يذكّر 07:55،
      // والاثنين 2027-01-25 إجازة رسمية في مصر فيُتخطّى!
      final now = DateTime(2027, 1, 24, 7, 0);
      final times = NotificationService.computeUpcomingPreShiftTimes(
        settings: settings,
        nowOverride: now,
        daysAhead: 3,
      );
      expect(times.isNotEmpty, isTrue);
      expect(times.first.remindAt, DateTime(2027, 1, 24, 7, 55));
      expect(times.any((t) => t.shiftStart.day == 25), isFalse);
      expect(times.any((t) => t.shiftStart.day == 26), isTrue);
    });

    test('fixes 472m late bug on fixed 8-16, 3x8h overlap, and midnight shift', () async {
      // 1) دوام ثابت 08:00 - 16:00 وبصمة يدوية الساعة 15:52 -> لا يُحسب 472 د تأخير!
      final fixed = WorkSchedule.egyptDefault();
      expect(
        GeofenceEngine.calculateLateMinutes(
          schedule: fixed,
          timestamp: DateTime(2027, 1, 1, 15, 52),
        ),
        isNull,
      );

      // 2) نظام 3 ورديات × 8 س (يبدأ 08:00) وبصمة 15:52 -> أقرب للوردية المسائية 16:00 (مبكراً 8 د -> 0)!
      final threeShift = WorkSchedule.egyptDefault().copyWith(
        shiftSystem: ShiftSystem.threeShifts8h,
        firstShiftStartHour: 8,
        firstShiftStartMinute: 0,
        activeShiftIndices: const {0, 1, 2},
      );
      expect(
        GeofenceEngine.calculateLateMinutes(
          schedule: threeShift,
          timestamp: DateTime(2027, 1, 1, 15, 52),
        ),
        0,
      );
      expect(
        GeofenceEngine.calculateLateMinutes(
          schedule: threeShift,
          timestamp: DateTime(2027, 1, 1, 16, 20),
        ),
        20,
      );
      // 23:55 -> أقرب لمنتصف الليل 00:00 (مبكراً 5 د -> 0)!
      expect(
        GeofenceEngine.calculateLateMinutes(
          schedule: threeShift,
          timestamp: DateTime(2027, 1, 1, 23, 55),
        ),
        0,
      );

      // 3) إعادة حساب السجلات القديمة تصلّح سجل 472 د تلقائياً!
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      await storage.saveRecords([
        AttendanceRecord(
          id: 'old-472',
          locationId: 'hq',
          locationName: 'Port',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2027, 1, 1, 15, 52),
          status: AttendanceStatus.confirmed,
          lateMinutes: 472,
        ),
      ]);
      final controller = AppController(storage);
      expect(controller.records.first.lateMinutes, 472);
      await controller.recalculateAllLateMinutes();
      expect(controller.records.first.lateMinutes, isNull);
    });

    test('generates 10-day month rotation (2-11 / 12-21 / 22-1)', () {
      final list = ShiftCalendarWidget.buildMonthDay10Rotation(
        year: 2027,
        month: 1,
        monthsCount: 2,
        startingShiftIndex: 0,
        shiftCount: 3,
      );
      expect(list.length, 6);
      // يناير 2–11 (وردية 0)
      expect(list[0].startDate, DateTime(2027, 1, 2));
      expect(list[0].endDate, DateTime(2027, 1, 11));
      expect(list[0].shiftIndex, 0);
      // يناير 12–21 (وردية 1)
      expect(list[1].startDate, DateTime(2027, 1, 12));
      expect(list[1].endDate, DateTime(2027, 1, 21));
      expect(list[1].shiftIndex, 1);
      // يناير 22 – فبراير 1 (وردية 2)
      expect(list[2].startDate, DateTime(2027, 1, 22));
      expect(list[2].endDate, DateTime(2027, 2, 1));
      expect(list[2].shiftIndex, 2);
      // فبراير 2–11 (وردية 0)
      expect(list[3].startDate, DateTime(2027, 2, 2));
      expect(list[3].endDate, DateTime(2027, 2, 11));
      expect(list[3].shiftIndex, 0);

      // عكس الترتيب: ص (0) -> ل (2) -> م (1) -> ص (0)
      final rev = ShiftCalendarWidget.buildMonthDay10Rotation(
        year: 2027,
        month: 1,
        monthsCount: 2,
        startingShiftIndex: 0,
        shiftCount: 3,
        reverseOrder: true,
      );
      expect(rev[0].shiftIndex, 0);
      expect(rev[1].shiftIndex, 2);
      expect(rev[2].shiftIndex, 1);
      expect(rev[3].shiftIndex, 0);

      // بداية من يوم 1: 1-10 / 11-20 / 21-31 يناير ثم 1-10 فبراير
      final day1 = ShiftCalendarWidget.buildMonthDay10Rotation(
        year: 2027,
        month: 1,
        monthsCount: 2,
        startingShiftIndex: 0,
        shiftCount: 3,
        cycleStartDay: 1,
      );
      expect(day1[0].startDate, DateTime(2027, 1, 1));
      expect(day1[0].endDate, DateTime(2027, 1, 10));
      expect(day1[1].startDate, DateTime(2027, 1, 11));
      expect(day1[1].endDate, DateTime(2027, 1, 20));
      expect(day1[2].startDate, DateTime(2027, 1, 21));
      expect(day1[2].endDate, DateTime(2027, 1, 31));
      expect(day1[3].startDate, DateTime(2027, 2, 1));

      // بداية من يوم 5: 5-14 / 15-24 / 25-4 فبراير
      final day5 = ShiftCalendarWidget.buildMonthDay10Rotation(
        year: 2027,
        month: 1,
        monthsCount: 1,
        startingShiftIndex: 1,
        shiftCount: 3,
        cycleStartDay: 5,
      );
      expect(day5[0].startDate, DateTime(2027, 1, 5));
      expect(day5[0].endDate, DateTime(2027, 1, 14));
      expect(day5[2].startDate, DateTime(2027, 1, 25));
      expect(day5[2].endDate, DateTime(2027, 2, 4));
      expect(day5[0].shiftIndex, 1);
    });

    test('evaluates periodic auto-backup due schedule (off/day/week/month)', () {
      final now = DateTime(2027, 1, 10, 12, 0);
      expect(
        BackupService.isAutoBackupDue(
          interval: 'off',
          lastAutoBackupAt: null,
          nowOverride: now,
        ),
        isFalse,
      );
      expect(
        BackupService.isAutoBackupDue(
          interval: 'daily',
          lastAutoBackupAt: DateTime(2027, 1, 9, 10, 0).toIso8601String(),
          nowOverride: now,
        ),
        isTrue,
      );
      expect(
        BackupService.isAutoBackupDue(
          interval: 'weekly',
          lastAutoBackupAt: DateTime(2027, 1, 6, 12, 0).toIso8601String(),
          nowOverride: now,
        ),
        isFalse,
      );
      expect(
        BackupService.isAutoBackupDue(
          interval: 'monthly',
          lastAutoBackupAt: DateTime(2026, 12, 1, 12, 0).toIso8601String(),
          nowOverride: now,
        ),
        isTrue,
      );
    });

    test('sorts saved shift ranges: active first, upcoming next, past last', () {
      final list = [
        ShiftAssignment(
          id: 'past-old',
          startDate: DateTime(2026, 12, 12),
          endDate: DateTime(2026, 12, 21),
          shiftIndex: 1,
        ),
        ShiftAssignment(
          id: 'future-2',
          startDate: DateTime(2027, 2, 2),
          endDate: DateTime(2027, 2, 11),
          shiftIndex: 0,
        ),
        ShiftAssignment(
          id: 'past-recent',
          startDate: DateTime(2026, 12, 22),
          endDate: DateTime(2027, 1, 1),
          shiftIndex: 2,
        ),
        ShiftAssignment(
          id: 'active',
          startDate: DateTime(2027, 1, 2),
          endDate: DateTime(2027, 1, 11),
          shiftIndex: 0,
        ),
        ShiftAssignment(
          id: 'future-1',
          startDate: DateTime(2027, 1, 12),
          endDate: DateTime(2027, 1, 21),
          shiftIndex: 2,
        ),
      ];

      // اليوم 5 يناير 2027 -> active أولاً، ثم future-1، ثم future-2، ثم past-recent، ثم past-old
      final sortedMid = ShiftCalendarWidget.sortAssignmentsForDisplay(
        list,
        now: DateTime(2027, 1, 5),
      );
      expect(
        sortedMid.map((e) => e.id).toList(),
        ['active', 'future-1', 'future-2', 'past-recent', 'past-old'],
      );

      // اليوم 1 يناير 2027 -> past-recent تكون حالية (تظهر أولاً) ثم active ثم future-1 ثم future-2 ثم past-old
      final sortedJan1 = ShiftCalendarWidget.sortAssignmentsForDisplay(
        list,
        now: DateTime(2027, 1, 1),
      );
      expect(
        sortedJan1.map((e) => e.id).toList(),
        ['past-recent', 'active', 'future-1', 'future-2', 'past-old'],
      );
    });

    test('computes home widget day number, days remaining, and shift countdown', () {
      final schedule = WorkSchedule.egyptDefault().copyWith(
        shiftSystem: ShiftSystem.threeShifts8h,
        firstShiftStartHour: 8,
        firstShiftStartMinute: 0,
        calendarAssignments: [
          ShiftAssignment(
            id: 'r1',
            startDate: DateTime(2027, 1, 2),
            endDate: DateTime(2027, 1, 11),
            shiftIndex: 0, // صباحية 08:00 - 16:00
          ),
          ShiftAssignment(
            id: 'r2',
            startDate: DateTime(2027, 1, 12),
            endDate: DateTime(2027, 1, 21),
            shiftIndex: 2, // ليلية 00:00 - 08:00
          ),
        ],
      );

      // اليوم 4 يناير الساعة 11:35 -> اليوم 3/10 • باقي 7 أيام | يخلص بعد 4 س 25 د
      final mid = WidgetService.computeShiftProgress(
        schedule: schedule,
        isEn: false,
        nowOverride: DateTime(2027, 1, 4, 11, 35),
      );
      expect(mid.daysInfo, 'اليوم 3/10 • باقي 7 أيام');
      expect(mid.timeLeft, 'يخلص بعد 4 س 25 د');
      expect(mid.progressPercent, 30);

      // اليوم 11 يناير الساعة 16:30 -> آخر يوم | انتهى الشفت
      final last = WidgetService.computeShiftProgress(
        schedule: schedule,
        isEn: false,
        nowOverride: DateTime(2027, 1, 11, 16, 30),
      );
      expect(last.daysInfo, 'اليوم 10/10 • آخر يوم');
      expect(last.timeLeft, 'انتهى الشفت');
      expect(last.progressPercent, 100);

      // اليوم 1 يناير (قبل بداية الجدول) -> الوردية القادمة غداً
      final before = WidgetService.computeShiftProgress(
        schedule: schedule,
        isEn: false,
        nowOverride: DateTime(2027, 1, 1, 10, 0),
      );
      expect(before.daysInfo, 'الوردية القادمة غداً');

      // اليوم 12 يناير الساعة 02:15 (وردية ليلية 00:00 - 08:00) -> يخلص بعد 5 س 45 د
      final night = WidgetService.computeShiftProgress(
        schedule: schedule,
        isEn: true,
        nowOverride: DateTime(2027, 1, 12, 2, 15),
      );
      expect(night.daysInfo, 'Day 1/10 • 9d left');
      expect(night.timeLeft, '5h 45m left');
    });
  });

  group('v1.4.0 features', () {
    test('round-trips v1.4.0 AppSettings fields cleanly', () {
      final s = AppSettings.defaults().copyWith(
        annualLeaveTotal: 30,
        casualLeaveTotal: 7,
        sickLeaveTotal: 14,
        rotationCycleStartDay: 5,
        rotationReverseOrder: true,
        rotationMonthsCount: 6,
        rotationStartShiftIndex: 2,
        hourlyRate: 100.0,
        overtimeMultiplier: 1.5,
        deductionMultiplier: 1.0,
        currencySymbol: 'ج.م',
        shiftChangeReminderEnabled: true,
        shiftChangeReminderHour: 21,
        forgotCheckoutReminderEnabled: true,
        forgotCheckoutDelayMinutes: 45,
        commuteReminderEnabled: true,
        commuteMinutes: 40,
      );
      final parsed = AppSettings.fromMap(s.toMap());
      expect(parsed.annualLeaveTotal, 30);
      expect(parsed.casualLeaveTotal, 7);
      expect(parsed.sickLeaveTotal, 14);
      expect(parsed.rotationCycleStartDay, 5);
      expect(parsed.rotationReverseOrder, isTrue);
      expect(parsed.rotationMonthsCount, 6);
      expect(parsed.rotationStartShiftIndex, 2);
      expect(parsed.hourlyRate, 100.0);
      expect(parsed.shiftChangeReminderHour, 21);
      expect(parsed.forgotCheckoutDelayMinutes, 45);
      expect(parsed.commuteReminderEnabled, isTrue);
      expect(parsed.commuteMinutes, 40);
    });

    test('computes monthly summary, overtime pay, late deduction, and missing checkout', () {
      final settings = AppSettings.defaults().copyWith(
        hourlyRate: 60.0,
        overtimeMultiplier: 1.5,
        deductionMultiplier: 1.0,
        currencySymbol: 'ج.م',
        globalSchedule: WorkSchedule.egyptDefault().copyWith(
          shiftSystem: ShiftSystem.threeShifts8h,
          firstShiftStartHour: 8,
          firstShiftStartMinute: 0,
        ),
      );
      final records = [
        // Day 1: 08:00 -> 18:00 (10h worked, 8h expected => 2h OT = 180 EGP), 0 late
        AttendanceRecord(
          id: 'e1',
          locationId: 'hq',
          locationName: 'Port',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2027, 1, 2, 8, 0),
          status: AttendanceStatus.confirmed,
        ),
        AttendanceRecord(
          id: 'x1',
          locationId: 'hq',
          locationName: 'Port',
          eventType: AttendanceEventType.exit,
          triggeredAt: DateTime(2027, 1, 2, 18, 0),
          status: AttendanceStatus.confirmed,
        ),
        // Day 2: check-in only (30m late => 30 EGP deduction), missing checkout
        AttendanceRecord(
          id: 'e2',
          locationId: 'hq',
          locationName: 'Port',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2027, 1, 3, 8, 30),
          status: AttendanceStatus.confirmed,
          lateMinutes: 30,
        ),
      ];
      final summary = ReportService.buildMonthlySummary(
        records: records,
        settings: settings,
        year: 2027,
        month: 1,
      );
      expect(summary.workDays, 2);
      expect(summary.missingCheckoutDays, 1);
      expect(summary.overtimeDuration, const Duration(hours: 2));
      expect(summary.lateMinutes, 30);
      expect(summary.overtimePay, closeTo(180.0, 0.01));
      expect(summary.lateDeduction, closeTo(30.0, 0.01));
      expect(summary.netAdjustment, closeTo(150.0, 0.01));
      expect(summary.punctualityPercent, closeTo(50.0, 0.01));
    });

    test('exports valid RFC 5545 .ics calendar for shift ranges', () {
      final schedule = WorkSchedule.egyptDefault().copyWith(
        shiftSystem: ShiftSystem.threeShifts8h,
        calendarAssignments: [
          ShiftAssignment(
            id: 'shift-1',
            startDate: DateTime(2027, 1, 2),
            endDate: DateTime(2027, 1, 11),
            shiftIndex: 0,
          ),
        ],
      );
      final ics = ReportService.buildShiftIcsCalendar(
        schedule: schedule,
        isEn: true,
      );
      expect(ics, contains('BEGIN:VCALENDAR'));
      expect(ics, contains('BEGIN:VEVENT'));
      expect(ics, contains('DTSTART;VALUE=DATE:20270102'));
      expect(ics, contains('DTEND;VALUE=DATE:20270112')); // exclusive end
      expect(ics, contains('END:VCALENDAR'));
    });

    test('computes shift-change eve reminders and commute reminders', () {
      final settings = AppSettings.defaults().copyWith(
        shiftChangeReminderEnabled: true,
        shiftChangeReminderHour: 20,
        commuteReminderEnabled: true,
        commuteMinutes: 45,
        skipEgyptianHolidays: false,
        globalSchedule: WorkSchedule.egyptDefault().copyWith(
          shiftSystem: ShiftSystem.threeShifts8h,
          firstShiftStartHour: 8,
          firstShiftStartMinute: 0,
          calendarAssignments: [
            ShiftAssignment(
              id: 'a1',
              startDate: DateTime(2027, 1, 2),
              endDate: DateTime(2027, 1, 11),
              shiftIndex: 0,
            ),
            ShiftAssignment(
              id: 'a2',
              startDate: DateTime(2027, 1, 12),
              endDate: DateTime(2027, 1, 21),
              shiftIndex: 1, // 16:00 start
            ),
          ],
        ),
      );
      final changes = NotificationService.computeShiftChangeReminders(
        settings: settings,
        nowOverride: DateTime(2027, 1, 10, 9, 0),
        daysAhead: 20,
      );
      expect(changes.length, 1);
      expect(changes.first.remindAt, DateTime(2027, 1, 11, 20, 0));
      expect(changes.first.shift.index, 1);

      final commutes = NotificationService.computeCommuteReminders(
        settings: settings,
        nowOverride: DateTime(2027, 1, 12, 10, 0),
        daysAhead: 2,
      );
      expect(commutes.isNotEmpty, isTrue);
      expect(commutes.first.remindAt, DateTime(2027, 1, 12, 15, 15));
    });

    test('AI Assistant computes month-over-month trend comparison', () {
      final settings = AppSettings.defaults();
      final records = [
        // Dec 2026: 2 late punches
        AttendanceRecord(
          id: 'd1',
          locationId: 'hq',
          locationName: 'HQ',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2026, 12, 5, 8, 30),
          status: AttendanceStatus.confirmed,
          lateMinutes: 30,
        ),
        AttendanceRecord(
          id: 'd2',
          locationId: 'hq',
          locationName: 'HQ',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2026, 12, 6, 8, 25),
          status: AttendanceStatus.confirmed,
          lateMinutes: 25,
        ),
        // Jan 2027: on time!
        AttendanceRecord(
          id: 'j1',
          locationId: 'hq',
          locationName: 'HQ',
          eventType: AttendanceEventType.enter,
          triggeredAt: DateTime(2027, 1, 2, 7, 55),
          status: AttendanceStatus.confirmed,
        ),
      ];
      final report = AiAssistantService.generateInsights(
        records: records,
        settings: settings,
        nowOverride: DateTime(2027, 1, 5, 10, 0),
      );
      expect(report.healthScore, 100);
      expect(report.prevMonthLateCount, 2);
      expect(report.healthScoreDelta, greaterThan(0));
      expect(report.monthTrendSummary, contains('أفضل'));
    });
  });
}
