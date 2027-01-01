import 'dart:math' as math;
import '../models/models.dart';
import 'egypt_holidays.dart';

/// نتيجة انتقال المستخدم داخل أو خارج سياج جغرافي (دائرة أو مضلع).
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

/// محرك حساب المسافات والسياج الجغرافي (Circle + Polygon) مع منع التذبذب والتحقق من الورديات والتقويم.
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

  /// يتحقق مما إذا كانت النقطة داخل المضلع باستخدام خوارزمية Ray Casting.
  static bool isPointInPolygon({
    required double latitude,
    required double longitude,
    required List<GeoPoint> polygon,
  }) {
    if (polygon.length < 3) return false;
    var inside = false;
    for (int i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final yi = polygon[i].latitude;
      final xi = polygon[i].longitude;
      final yj = polygon[j].latitude;
      final xj = polygon[j].longitude;

      final intersects =
          ((yi > latitude) != (yj > latitude)) &&
          (longitude <
              (xj - xi) * (latitude - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) +
                  xi);
      if (intersects) inside = !inside;
    }
    return inside;
  }

  /// يحسب أقصر مسافة من نقطة إلى حدود المضلع بالمتر (للاستخدام في منع التذبذب وعرض البُعد).
  static double distanceToPolygonMeters({
    required double latitude,
    required double longitude,
    required List<GeoPoint> polygon,
  }) {
    if (polygon.isEmpty) return double.infinity;
    if (polygon.length == 1) {
      return distanceMeters(
        lat1: latitude,
        lon1: longitude,
        lat2: polygon.first.latitude,
        lon2: polygon.first.longitude,
      );
    }

    // تقريب مسطح دقيق للمسافات المحلية (أقل من بضعة كيلومترات).
    final refLatRad = _degToRad(latitude);
    final metersPerDegLat = 111320.0;
    final metersPerDegLon = 111320.0 * math.cos(refLatRad);

    double best = double.infinity;
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i];
      final b = polygon[(i + 1) % polygon.length];

      final ax = (a.longitude - longitude) * metersPerDegLon;
      final ay = (a.latitude - latitude) * metersPerDegLat;
      final bx = (b.longitude - longitude) * metersPerDegLon;
      final by = (b.latitude - latitude) * metersPerDegLat;

      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;
      final t = lenSq == 0 ? 0.0 : ((-ax * dx - ay * dy) / lenSq).clamp(0.0, 1.0);
      final px = ax + t * dx;
      final py = ay + t * dy;
      final dist = math.sqrt(px * px + py * py);
      if (dist < best) best = dist;
    }
    return best;
  }

  /// يحسب الدائرة المحيطة بالمضلع (مركز + أكبر نصف قطر) لتسجيلها في نظام الخلفية بأندرويد/iOS.
  static ({double latitude, double longitude, double radiusMeters})
  boundingCircle(List<GeoPoint> polygon) {
    if (polygon.isEmpty) {
      return (latitude: 30.0444, longitude: 31.2357, radiusMeters: 150.0);
    }
    var sumLat = 0.0;
    var sumLon = 0.0;
    for (final p in polygon) {
      sumLat += p.latitude;
      sumLon += p.longitude;
    }
    final centerLat = sumLat / polygon.length;
    final centerLon = sumLon / polygon.length;

    var maxRadius = 0.0;
    for (final p in polygon) {
      final d = distanceMeters(
        lat1: centerLat,
        lon1: centerLon,
        lat2: p.latitude,
        lon2: p.longitude,
      );
      if (d > maxRadius) maxRadius = d;
    }

    return (
      latitude: centerLat,
      longitude: centerLon,
      radiusMeters: math.max(50.0, maxRadius + 20.0),
    );
  }

  /// يقدّر مساحة المضلع بالمتر المربع (معادلة Shoelace في الإحداثيات المحلية).
  static double polygonAreaSquareMeters(List<GeoPoint> polygon) {
    if (polygon.length < 3) return 0.0;
    final refLat =
        polygon.map((p) => p.latitude).reduce((a, b) => a + b) / polygon.length;
    final metersPerDegLat = 111320.0;
    final metersPerDegLon = 111320.0 * math.cos(_degToRad(refLat));

    double area = 0.0;
    for (var i = 0; i < polygon.length; i++) {
      final j = (i + 1) % polygon.length;
      final xi = polygon[i].longitude * metersPerDegLon;
      final yi = polygon[i].latitude * metersPerDegLat;
      final xj = polygon[j].longitude * metersPerDegLon;
      final yj = polygon[j].latitude * metersPerDegLat;
      area += xi * yj - xj * yi;
    }
    return area.abs() / 2.0;
  }

  /// المسافة بالمتر إلى موقع عمل (0 إذا كان داخل المضلع، أو المسافة لأقرب حد).
  static double distanceToLocation({
    required WorkLocation location,
    required double latitude,
    required double longitude,
  }) {
    if (location.isPolygon) {
      if (isPointInPolygon(
        latitude: latitude,
        longitude: longitude,
        polygon: location.polygonPoints,
      )) {
        return 0.0;
      }
      return distanceToPolygonMeters(
        latitude: latitude,
        longitude: longitude,
        polygon: location.polygonPoints,
      );
    }
    return distanceMeters(
      lat1: latitude,
      lon1: longitude,
      lat2: location.latitude,
      lon2: location.longitude,
    );
  }

  /// يحدد ما إذا كان الموقع الجغرافي داخل السياج مع مراعاة هامش منع التذبذب.
  static bool isInsideLocation({
    required WorkLocation location,
    required double latitude,
    required double longitude,
    required bool wasInside,
    required double hysteresisMeters,
  }) {
    if (location.isPolygon) {
      final insidePoly = isPointInPolygon(
        latitude: latitude,
        longitude: longitude,
        polygon: location.polygonPoints,
      );
      if (insidePoly) return true;
      if (!wasInside) return false;
      final borderDist = distanceToPolygonMeters(
        latitude: latitude,
        longitude: longitude,
        polygon: location.polygonPoints,
      );
      return borderDist <= hysteresisMeters;
    }

    final dist = distanceMeters(
      lat1: latitude,
      lon1: longitude,
      lat2: location.latitude,
      lon2: location.longitude,
    );
    return wasInside
        ? dist <= (location.radiusMeters + hysteresisMeters)
        : dist <= location.radiusMeters;
  }

  /// يقيّم موقع الجهاز الحالي مقابل جميع مواقع العمل المفعّلة (دائرة ومضلع).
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

      final wasInside = loc.currentlyInside;
      final isNowInside = isInsideLocation(
        location: loc,
        latitude: latitude,
        longitude: longitude,
        wasInside: wasInside,
        hysteresisMeters: settings.hysteresisMeters,
      );

      final dist = distanceToLocation(
        location: loc,
        latitude: latitude,
        longitude: longitude,
      );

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
    if (settings.skipEgyptianHolidays) {
      final holiday = EgyptHolidays.holidayForDate(timestamp);
      if (holiday != null) {
        return (
          shouldAlert: false,
          reason: 'إجازة رسمية في مصر: ${holiday.nameAr}',
        );
      }
    }
    if (location.useSchedule) {
      final schedule = location.effectiveSchedule(settings.globalSchedule);
      if (!schedule.shouldTrigger(timestamp, eventType)) {
        return (shouldAlert: false, reason: 'خارج أيام أو ساعات العمل');
      }
    }
    return (shouldAlert: true, reason: null);
  }

  /// يحسب عدد دقائق التأخير عند بصمة الحضور فقط (بعد خصم فترة السماح `graceMinutes`).
  /// يختار الوردية الأقرب لوقت البصمة (مع معالجة منتصف الليل)، ويُرجع `0` داخل فترة السماح
  /// أو قبل موعد البدء، أو `null` إذا كان اليوم إجازة أو كانت البصمة بعيدة جداً عن بداية الوردية.
  static int? calculateLateMinutes({
    required WorkSchedule schedule,
    required DateTime timestamp,
  }) {
    final todayAssign = schedule.assignmentForDate(timestamp);
    if (todayAssign != null && todayAssign.isDayOff) {
      return null;
    }

    final nowMinutes = timestamp.hour * 60 + timestamp.minute;

    int signedDiff(int startMinutes) {
      var diff = nowMinutes - startMinutes;
      if (diff > 720) diff -= 1440;
      if (diff < -720) diff += 1440;
      return diff;
    }

    ShiftWindow? bestShift;
    int? bestDiff;

    final candidates = <ShiftWindow>[];
    if (todayAssign != null && !todayAssign.isDayOff) {
      final assigned = schedule
          .getShifts()
          .where((s) => s.index == todayAssign.shiftIndex)
          .toList();
      if (assigned.isNotEmpty) {
        candidates.addAll(assigned);
      }
    } else {
      candidates.addAll(schedule.getShifts());
    }

    for (final shift in candidates) {
      final diff = signedDiff(shift.startMinutesOfDay);
      // نافذة منطقية لبصمة الحضور: قبل البدء بـ (bufferBefore + 30د) أو بعد البدء حتى نصف مدة الوردية (بحد أقصى 4 ساعات).
      final earlyLimit = -(schedule.bufferMinutesBefore + 30);
      final lateLimit = math.min(240, shift.durationMinutes ~/ 2);
      if (diff < earlyLimit || diff > lateLimit) continue;

      if (bestDiff == null || diff.abs() < bestDiff.abs()) {
        bestDiff = diff;
        bestShift = shift;
      }
    }

    if (bestShift == null || bestDiff == null) return null;
    if (bestDiff <= schedule.graceMinutes) return 0;
    return bestDiff;
  }
}
