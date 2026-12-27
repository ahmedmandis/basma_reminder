import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:native_geofence/native_geofence.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'geofence_engine.dart';
import 'notification_service.dart';
import 'storage_service.dart';

/// رد فعل نظام التشغيل (Android GeofencingClient / iOS CLCircularRegion) في الخلفية.
/// يدعم السياج الدائري والمضلع (يفحص دقة المضلع عند توافر إحداثيات GPS).
@pragma('vm:entry-point')
Future<void> geofenceTriggeredCallback(GeofenceCallbackParams params) async {
  try {
    final storage = await StorageService.create();
    final settings = storage.loadSettings();
    final locations = storage.loadLocations();
    final now = params.triggeredAt ?? DateTime.now();

    final eventType = switch (params.event) {
      GeofenceEvent.enter || GeofenceEvent.dwell => AttendanceEventType.enter,
      GeofenceEvent.exit => AttendanceEventType.exit,
    };

    var updatedAny = false;
    final updatedLocations = [...locations];

    for (final active in params.geofences) {
      final idx = updatedLocations.indexWhere((l) => l.id == active.id);
      if (idx < 0) continue;

      final loc = updatedLocations[idx];
      var nowInside = eventType == AttendanceEventType.enter;

      // للمضلع: إذا وصلت إحداثيات GPS دقيقة، نتحقق من الدخول/الخروج الفعلي داخل الحدود المرسومة.
      if (loc.isPolygon && params.location != null) {
        nowInside = GeofenceEngine.isInsideLocation(
          location: loc,
          latitude: params.location!.latitude,
          longitude: params.location!.longitude,
          wasInside: loc.currentlyInside,
          hysteresisMeters: settings.hysteresisMeters,
        );
        if (nowInside == loc.currentlyInside) {
          continue;
        }
      }

      if (loc.currentlyInside == nowInside &&
          loc.lastTransitionAt != null &&
          now.difference(loc.lastTransitionAt!).inSeconds < 90) {
        continue;
      }

      final resolvedEvent = nowInside
          ? AttendanceEventType.enter
          : AttendanceEventType.exit;

      updatedLocations[idx] = loc.copyWith(
        currentlyInside: nowInside,
        lastTransitionAt: now,
      );
      updatedAny = true;

      final decision = GeofenceEngine.shouldTriggerAlert(
        location: updatedLocations[idx],
        eventType: resolvedEvent,
        settings: settings,
        timestamp: now,
      );

      if (!decision.shouldAlert) continue;

      double? distance;
      if (params.location != null) {
        distance = GeofenceEngine.distanceToLocation(
          location: loc,
          latitude: params.location!.latitude,
          longitude: params.location!.longitude,
        );
      }

      final recordId = const Uuid().v4();
      final int? lateMinutes = resolvedEvent == AttendanceEventType.enter
          ? GeofenceEngine.calculateLateMinutes(
              schedule: loc.effectiveSchedule(settings.globalSchedule),
              timestamp: now,
            )
          : null;

      final record = AttendanceRecord(
        id: recordId,
        locationId: loc.id,
        locationName: loc.name,
        eventType: resolvedEvent,
        triggeredAt: now,
        status: AttendanceStatus.pending,
        distanceMeters: distance,
        lateMinutes: lateMinutes,
      );
      await storage.upsertRecord(record);

      final reminder = PendingReminder(
        recordId: recordId,
        locationId: loc.id,
        locationName: loc.name,
        eventType: resolvedEvent,
        alertMode: loc.alertModeFor(resolvedEvent),
        repeatIntervalMinutes: loc.repeatIntervalMinutes,
        startedAt: now,
      );
      await storage.savePendingReminder(reminder);

      await NotificationService.showPunchReminder(
        reminder: reminder,
        settings: settings,
        maxRepeats: loc.maxRepeats,
      );
    }

    if (updatedAny) {
      await storage.saveLocations(updatedLocations);
    }
  } catch (e, st) {
    debugPrint('geofenceTriggeredCallback error: $e\n$st');
  }
}

/// يدير تسجيل السياج الجغرافي الأصلي في أندرويد وiOS (دائرة أو الدائرة المحيطة بالمضلع).
class BackgroundGeofenceService {
  static bool _initialized = false;

  static bool get isSupportedPlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static Future<void> initialize() async {
    if (!isSupportedPlatform || _initialized) return;
    try {
      await NativeGeofenceManager.instance.initialize();
      _initialized = true;
    } catch (e) {
      debugPrint('BackgroundGeofenceService.initialize error: $e');
    }
  }

  static Future<String?> syncGeofences({
    required List<WorkLocation> locations,
    required bool isMonitoringActive,
  }) async {
    if (!isSupportedPlatform) return null;

    try {
      await initialize();
      await NativeGeofenceManager.instance.removeAllGeofences();

      if (!isMonitoringActive) return null;

      final enabled = locations.where((l) => l.isEnabled).toList();
      for (final loc in enabled) {
        final triggers = <GeofenceEvent>{
          if (loc.notifyOnEnter) GeofenceEvent.enter,
          if (loc.notifyOnExit) GeofenceEvent.exit,
        };
        if (triggers.isEmpty) continue;

        double lat = loc.latitude;
        double lng = loc.longitude;
        double radius = loc.radiusMeters;

        if (loc.isPolygon) {
          final bounds = GeofenceEngine.boundingCircle(loc.polygonPoints);
          lat = bounds.latitude;
          lng = bounds.longitude;
          radius = bounds.radiusMeters;
        }

        final geofence = Geofence(
          id: loc.id,
          location: Location(latitude: lat, longitude: lng),
          radiusMeters: radius.clamp(50.0, 5000.0),
          triggers: triggers,
          iosSettings: const IosGeofenceSettings(initialTrigger: false),
          androidSettings: const AndroidGeofenceSettings(
            initialTriggers: {},
            loiteringDelay: Duration(seconds: 20),
            notificationResponsiveness: Duration(seconds: 30),
          ),
        );

        await NativeGeofenceManager.instance.createGeofence(
          geofence,
          geofenceTriggeredCallback,
        );
      }
      return null;
    } catch (e) {
      debugPrint('syncGeofences error: $e');
      return e.toString();
    }
  }
}
