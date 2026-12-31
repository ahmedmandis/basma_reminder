import 'dart:async';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:native_geofence/native_geofence.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'geofence_engine.dart';
import 'notification_service.dart';
import 'storage_service.dart';
import 'widget_service.dart';

/// رد فعل نظام التشغيل (Android GeofencingClient / iOS CLCircularRegion) في الخلفية.
/// يدعم السياج الدائري والمضلع مع تهيئة آمنة للمعزول وتسجيل أحداث التشخيص.
@pragma('vm:entry-point')
Future<void> geofenceTriggeredCallback(GeofenceCallbackParams params) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
  } catch (_) {}

  StorageService? storage;
  try {
    storage = await StorageService.create();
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
      if (idx < 0) {
        await storage.addDiagLog(
          'حدث ${params.event.name} لمعرّف غير موجود: ${active.id}',
        );
        continue;
      }

      final loc = updatedLocations[idx];
      var nowInside = eventType == AttendanceEventType.enter;

      double? fixLat = params.location?.latitude;
      double? fixLon = params.location?.longitude;

      // للمضلع: عند عبور الدائرة المحيطة نحاول أخذ قراءة GPS دقيقة حتى لا يُفقد الدخول/الخروج.
      if (loc.isPolygon) {
        if (fixLat == null || fixLon == null) {
          try {
            final fresh = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 6),
              ),
            );
            fixLat = fresh.latitude;
            fixLon = fresh.longitude;
          } catch (_) {}
        }

        if (fixLat != null && fixLon != null) {
          final exactInside = GeofenceEngine.isInsideLocation(
            location: loc,
            latitude: fixLat,
            longitude: fixLon,
            wasInside: loc.currentlyInside,
            hysteresisMeters: settings.hysteresisMeters,
          );
          if (exactInside == loc.currentlyInside) {
            // إذا كان حدث دخول للدائرة المحيطة وما زال على الحافة، نحاول قراءة أدق مرة واحدة.
            if (eventType == AttendanceEventType.enter && !loc.currentlyInside) {
              try {
                final fresh = await Geolocator.getCurrentPosition(
                  locationSettings: const LocationSettings(
                    accuracy: LocationAccuracy.best,
                    timeLimit: Duration(seconds: 6),
                  ),
                );
                fixLat = fresh.latitude;
                fixLon = fresh.longitude;
                final retryInside = GeofenceEngine.isInsideLocation(
                  location: loc,
                  latitude: fixLat,
                  longitude: fixLon,
                  wasInside: loc.currentlyInside,
                  hysteresisMeters: settings.hysteresisMeters,
                );
                if (retryInside) {
                  nowInside = true;
                } else {
                  await storage.addDiagLog(
                    'تخطي (${loc.name}): عبر الدائرة المحيطة لكن خارج المضلع',
                  );
                  continue;
                }
              } catch (_) {
                // عند فشل GPS الدقيق نعتمد حدث النظام حتى لا نضيّع البصمة.
                await storage.addDiagLog(
                  'ملاحظة (${loc.name}): فشل GPS الدقيق للمضلع، اعتماد حدث النظام',
                );
              }
            } else {
              await storage.addDiagLog(
                'تخطي (${loc.name}): لم تتغير الحالة داخل المضلع',
              );
              continue;
            }
          } else {
            nowInside = exactInside;
          }
        }
      }

      await storage.addDiagLog(
        'استلام حدث ${params.event.name} (${loc.name})',
      );

      if (loc.currentlyInside == nowInside) {
        await storage.addDiagLog(
          'تخطي (${loc.name}): الجهاز مسجّل بالفعل ${nowInside ? "بالداخل" : "بالخارج"}',
        );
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

      if (!decision.shouldAlert) {
        await storage.addDiagLog(
          'تخطي إشعار ${resolvedEvent.shortLabelAr} (${loc.name}): ${decision.reason ?? "غير مسموح"}',
        );
        continue;
      }

      if (resolvedEvent == AttendanceEventType.enter) {
        final confirmedRecently = storage.loadRecords().any(
          (r) =>
              !r.isSimulated &&
              r.locationId == loc.id &&
              r.eventType == AttendanceEventType.enter &&
              r.status == AttendanceStatus.confirmed &&
              now.difference(r.triggeredAt).inMinutes < 180,
        );
        if (confirmedRecently) {
          await storage.addDiagLog(
            'تخطي حضور (${loc.name}): تم تأكيد بصمة الحضور مسبقاً',
          );
          continue;
        }
      }

      double? distance;
      if (fixLat != null && fixLon != null) {
        distance = GeofenceEngine.distanceToLocation(
          location: loc,
          latitude: fixLat,
          longitude: fixLon,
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
      await WidgetService.syncState(
        settings: settings,
        records: storage.loadRecords(),
        pending: reminder,
      );
      await storage.addDiagLog(
        'تم إطلاق إشعار ${resolvedEvent.shortLabelAr} (${loc.name})',
      );
    }

    if (updatedAny) {
      await storage.saveLocations(updatedLocations);
    }
  } catch (e, st) {
    debugPrint('geofenceTriggeredCallback error: $e\n$st');
    try {
      await storage?.addDiagLog('خطأ في خلفية السياج: $e');
    } catch (_) {}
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

  static Future<List<String>> getRegisteredGeofenceIds() async {
    if (!isSupportedPlatform) return const [];
    try {
      await initialize();
      final list = await NativeGeofenceManager.instance
          .getRegisteredGeofences();
      return list.map((g) => g.id).toList();
    } catch (e) {
      debugPrint('getRegisteredGeofenceIds error: $e');
      return const [];
    }
  }

  static Future<String?> syncGeofences({
    required List<WorkLocation> locations,
    required bool isMonitoringActive,
  }) async {
    if (!isSupportedPlatform) return null;

    try {
      await initialize();
      try {
        await NativeGeofenceManager.instance.removeAllGeofences();
      } catch (e) {
        debugPrint('removeAllGeofences warning: $e');
      }

      if (!isMonitoringActive) return null;

      final gpsEnabled = await Geolocator.isLocationServiceEnabled();
      if (!gpsEnabled) {
        return 'خدمة الموقع (GPS) مغلقة — فعّلها ثم أعد تسجيل السياج';
      }

      final enabled = locations.where((l) => l.isEnabled).toList();
      final errors = <String>[];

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
          androidSettings: AndroidGeofenceSettings(
            initialTriggers: {
              if (loc.notifyOnEnter) GeofenceEvent.enter,
            },
            loiteringDelay: const Duration(seconds: 15),
            notificationResponsiveness: const Duration(seconds: 5),
          ),
        );

        try {
          await NativeGeofenceManager.instance.createGeofence(
            geofence,
            geofenceTriggeredCallback,
          );
        } catch (e) {
          errors.add('${loc.name}: $e');
        }
      }

      if (errors.isNotEmpty) {
        return errors.join(' | ');
      }
      return null;
    } catch (e) {
      debugPrint('syncGeofences error: $e');
      return e.toString();
    }
  }
}
