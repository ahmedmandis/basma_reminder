import 'package:basma_reminder/main.dart';
import 'package:basma_reminder/models/models.dart';
import 'package:basma_reminder/services/app_controller.dart';
import 'package:basma_reminder/services/export_service.dart';
import 'package:basma_reminder/services/geofence_engine.dart';
import 'package:basma_reminder/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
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
      expect(find.text('No work location added yet'), findsOneWidget);
    });
  });
}
