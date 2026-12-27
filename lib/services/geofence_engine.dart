import 'dart:math' as math;
import '../models/models.dart';

/// نتيجة انتقال المستخدم داخل أو خارج سياج جغرافي.
class GeofenceTransition {
  final WorkLocation location;
  final AttendanceEventType eventType;
  final double distanceMeters;
  final DateTime timestamp;
  final bool shouldAlert;
  final String? skipReason;

  const GeofenceTransition({
    required this.location,
    required this.eventType,
    required this.distanceMeters,
    required this.timestamp,
    required this.shouldAlert,
    this.skipReason,
  });
}

/// محرك حساب المسافات والسياج الجغرافي مع منع التذبذب (Hysteresis) والتحقق من الدوام.
class GeofenceEngine {
  static const double _earthRadiusMeters = 6371000.0;

  /// حساب المسافة الدقيقة بين نقطتين جغرافيتين بالمتر (معادلة Haversine).
  static double distanceMeters({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusMeters * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// يقيّم موقع الجهاز الحالي مقابل جميع مواقع العمل المفعّلة.
  /// يُرجع الانتقالات التي حدثت فقط (دخول أو خروج) مع تحديث حالة `currentlyInside`.
  static ({
    List<WorkLocation> updatedLocations,
    List<GeofenceTransition> transitions,
  }) evaluatePosition({
    required List<WorkLocation> locations,
    required double latitude,
    required double longitude,
    required AppSettings settings,
    required DateTime timestamp,
  }) {
    final updated = <WorkLocation>[];
    final transitions = <GeofenceTransition>[];

    for (final loc in locations) {
      if (!loc.isEnabled) {
        updated.add(loc);
        continue;
      }

      final dist = distanceMeters(
        lat1: latitude,
        lon1: longitude,
        lat2: loc.latitude,
        lon2: loc.longitude,
      );

      final enterThreshold = loc.radiusMeters;
      final exitThreshold = loc.radiusMeters + settings.hysteresisMeters;

      final bool wasInside = loc.currentlyInside;
      final bool isNowInside;
      if (wasInside) {
        // لتفادي التذبذب عند حافة الدائرة (مثال 149-151 م)، لا يُعدّ خارجاً إلا بعد تجاوز الهامش.
        isNowInside = dist <= exitThreshold;
      } else {
        isNowInside = dist <= enterThreshold;
      }

      if (wasInside != isNowInside) {
        final eventType = isNowInside
            ? AttendanceEventType.enter
            : AttendanceEventType.exit;
        final newLoc = loc.copyWith(
          currentlyInside: isNowInside,
          lastTransitionAt: timestamp,
        );
        updated.add(newLoc);

        final decision = shouldTriggerAlert(
          location: newLoc,
          eventType: eventType,
          settings: settings,
          timestamp: timestamp,
        );
        transitions.add(
          GeofenceTransition(
            location: newLoc,
            eventType: eventType,
            distanceMeters: dist,
            timestamp: timestamp,
            shouldAlert: decision.shouldAlert,
            skipReason: decision.reason,
          ),
        );
      } else {
        updated.add(loc);
      }
    }

    return (updatedLocations: updated, transitions: transitions);
  }

  /// يتحقق مما إذا كان يجب إطلاق تنبيه لحدث دخول أو خروج معيّن.
  static ({bool shouldAlert, String? reason}) shouldTriggerAlert({
    required WorkLocation location,
    required AttendanceEventType eventType,
    required AppSettings settings,
    required DateTime timestamp,
  }) {
    if (!settings.isMonitoringActive) {
      return (shouldAlert: false, reason: 'المراقبة متوقفة مؤقتاً');
    }
    if (!location.isEnabled) {
      return (shouldAlert: false, reason: 'الموقع غير مفعّل');
    }
    if (eventType == AttendanceEventType.enter && !location.notifyOnEnter) {
      return (shouldAlert: false, reason: 'تنبيه الوصول معطّل لهذا الموقع');
    }
    if (eventType == AttendanceEventType.exit && !location.notifyOnExit) {
      return (shouldAlert: false, reason: 'تنبيه المغادرة معطّل لهذا الموقع');
    }
    if (location.useSchedule) {
      final schedule = location.effectiveSchedule(settings.globalSchedule);
      if (!schedule.shouldTrigger(timestamp, eventType)) {
        return (shouldAlert: false, reason: 'خارج أيام أو ساعات العمل');
      }
    }
    return (shouldAlert: true, reason: null);
  }
}
