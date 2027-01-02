import 'dart:convert';
import '../utils/formatters.dart';

/// نقطة جغرافية بسيطة (خط عرض وخط طول) لحدود السياج الجغرافي المضلع.
class GeoPoint {
  final double latitude;
  final double longitude;

  const GeoPoint({required this.latitude, required this.longitude});

  Map<String, dynamic> toMap() => {
    'lat': latitude,
    'lng': longitude,
  };

  factory GeoPoint.fromMap(Map<String, dynamic> map) => GeoPoint(
    latitude: (map['lat'] as num?)?.toDouble() ?? 0.0,
    longitude: (map['lng'] as num?)?.toDouble() ?? 0.0,
  );
}

/// شكل السياج الجغرافي (دائرة بنصف قطر أو مضلع مخصّص بالتحديد على الخريطة).
enum GeofenceShape { circle, polygon }

extension GeofenceShapeX on GeofenceShape {
  String label({bool isEn = false}) => switch (this) {
    GeofenceShape.circle => isEn ? 'Circle' : 'دائرة',
    GeofenceShape.polygon => isEn ? 'Polygon Area' : 'تحديد الحدود (مضلع)',
  };

  String toJson() => name;

  static GeofenceShape fromJson(String? value) {
    return GeofenceShape.values.firstWhere(
      (e) => e.name == value,
      orElse: () => GeofenceShape.circle,
    );
  }
}

/// تعيين وردية (أو إجازة) على مدى أيام محدد من التقويم.
class ShiftAssignment {
  final String id;
  final DateTime startDate; // YYYY-MM-DD (local date only)
  final DateTime endDate; // YYYY-MM-DD (inclusive)

  /// `-1` = إجازة (Day Off)، أو `0..2` لنظام 3 ورديات / `0..1` لنظام ورديتين / `0` للدوام الثابت.
  final int shiftIndex;

  /// هل تم تبديل هذه الوردية مع زميل؟
  final bool isSwapped;
  final String? swappedWith;

  const ShiftAssignment({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.shiftIndex,
    this.isSwapped = false,
    this.swappedWith,
  });

  bool get isDayOff => shiftIndex < 0;

  DateTime get normalizedStart =>
      DateTime(startDate.year, startDate.month, startDate.day);
  DateTime get normalizedEnd =>
      DateTime(endDate.year, endDate.month, endDate.day);

  bool coversDate(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    return !d.isBefore(normalizedStart) && !d.isAfter(normalizedEnd);
  }

  int get dayCount => normalizedEnd.difference(normalizedStart).inDays + 1;

  Map<String, dynamic> toMap() => {
    'id': id,
    'startDate': formatIsoDateKey(normalizedStart),
    'endDate': formatIsoDateKey(normalizedEnd),
    'shiftIndex': shiftIndex,
    'isSwapped': isSwapped,
    'swappedWith': swappedWith,
  };

  factory ShiftAssignment.fromMap(Map<String, dynamic> map) {
    final s = DateTime.tryParse(map['startDate'] as String? ?? '') ??
        DateTime.now();
    final e = DateTime.tryParse(map['endDate'] as String? ?? '') ?? s;
    return ShiftAssignment(
      id: map['id'] as String? ?? '',
      startDate: DateTime(s.year, s.month, s.day),
      endDate: DateTime(e.year, e.month, e.day),
      shiftIndex: (map['shiftIndex'] as num?)?.toInt() ?? 0,
      isSwapped: map['isSwapped'] as bool? ?? false,
      swappedWith: map['swappedWith'] as String?,
    );
  }
}

/// نوع التنبيه المطلوب عند الوصول أو المغادرة.
enum AlertMode {
  /// إشعار عادي لمرة واحدة بصوت واهتزاز.
  notification,

  /// منبه قوي متكرر كل عدة دقائق حتى يؤكد المستخدم البصمة.
  repeatingAlarm,
}

extension AlertModeX on AlertMode {
  String get labelAr => switch (this) {
    AlertMode.notification => 'إشعار عادي',
    AlertMode.repeatingAlarm => 'منبه متكرر',
  };

  String get descriptionAr => switch (this) {
    AlertMode.notification => 'إشعار واحد مع صوت واهتزاز',
    AlertMode.repeatingAlarm => 'يتكرر تلقائياً حتى تضغط «تمت البصمة»',
  };

  String toJson() => name;

  static AlertMode fromJson(String? value) {
    return AlertMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AlertMode.notification,
    );
  }
}

/// نظام العمل (ثابت / 3 ورديات × 8 ساعات / ورديتان × 12 ساعة).
enum ShiftSystem {
  /// دوام ثابت (ساعة بداية ونهاية محددة).
  fixed,

  /// نظام 8 ساعات — 3 ورديات (صباحية / مسائية / ليلية).
  threeShifts8h,

  /// نظام 12 ساعة — ورديتان (نهارية / ليلية).
  twoShifts12h,
}

extension ShiftSystemX on ShiftSystem {
  int get shiftCount => switch (this) {
    ShiftSystem.fixed => 1,
    ShiftSystem.threeShifts8h => 3,
    ShiftSystem.twoShifts12h => 2,
  };

  int get shiftHours => switch (this) {
    ShiftSystem.fixed => 0,
    ShiftSystem.threeShifts8h => 8,
    ShiftSystem.twoShifts12h => 12,
  };

  String label({bool isEn = false}) => switch (this) {
    ShiftSystem.fixed => isEn ? 'Fixed Hours' : 'دوام ثابت',
    ShiftSystem.threeShifts8h => isEn ? '3 Shifts (8h)' : '3 ورديات (8 س)',
    ShiftSystem.twoShifts12h => isEn ? '2 Shifts (12h)' : 'ورديتان (12 س)',
  };

  String toJson() => name;

  static ShiftSystem fromJson(String? value) {
    return ShiftSystem.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ShiftSystem.fixed,
    );
  }
}

/// نافذة وردية واحدة محسوبة بدقة.
class ShiftWindow {
  final int index;
  final int startMinutesOfDay; // 0..1439
  final int durationMinutes; // e.g. 480 or 720
  final ShiftSystem system;

  const ShiftWindow({
    required this.index,
    required this.startMinutesOfDay,
    required this.durationMinutes,
    required this.system,
  });

  int get startHour => (startMinutesOfDay ~/ 60) % 24;
  int get startMinute => startMinutesOfDay % 60;

  int get endMinutesTotal => startMinutesOfDay + durationMinutes;
  int get endHour => (endMinutesTotal ~/ 60) % 24;
  int get endMinute => endMinutesTotal % 60;

  bool get crossesMidnight => endMinutesTotal > 1440;

  String shortName({bool isEn = false}) {
    if (system == ShiftSystem.fixed) {
      return isEn ? 'Fixed' : 'دوام ثابت';
    }
    if (system == ShiftSystem.twoShifts12h) {
      return index == 0 ? (isEn ? 'Day' : 'نهارية') : (isEn ? 'Night' : 'ليلية');
    }
    return switch (index) {
      0 => isEn ? 'Morning' : 'صباحية',
      1 => isEn ? 'Evening' : 'مسائية',
      _ => isEn ? 'Night' : 'ليلية',
    };
  }

  String timeRange({bool isEn = false}) {
    final s = formatHourMinute12(startHour, startMinute, isEn: isEn);
    final e = formatHourMinute12(endHour, endMinute, isEn: isEn);
    return '$s - $e';
  }

  bool matchesMinutes({
    required int nowMinutes,
    required int bufferBefore,
    required int bufferAfter,
    required bool checkFromPreviousDay,
  }) {
    final windowStart = startMinutesOfDay - bufferBefore;
    final windowEnd = endMinutesTotal + bufferAfter;

    if (!checkFromPreviousDay) {
      return nowMinutes >= windowStart && nowMinutes <= windowEnd;
    }
    if (windowEnd <= 1440) return false;
    return (nowMinutes + 1440) <= windowEnd;
  }
}

/// نوع الحدث في السجل.
enum AttendanceEventType { enter, exit }

extension AttendanceEventTypeX on AttendanceEventType {
  String get labelAr => switch (this) {
    AttendanceEventType.enter => 'وصول (حضور)',
    AttendanceEventType.exit => 'مغادرة (انصراف)',
  };

  String get shortLabelAr => switch (this) {
    AttendanceEventType.enter => 'حضور',
    AttendanceEventType.exit => 'انصراف',
  };

  String shortLabel({bool isEn = false}) => switch (this) {
    AttendanceEventType.enter => isEn ? 'Check-in' : 'حضور',
    AttendanceEventType.exit => isEn ? 'Check-out' : 'انصراف',
  };

  String actionPrompt({bool isEn = false}) => switch (this) {
    AttendanceEventType.enter =>
      isEn ? "Don't forget to punch in" : 'لا تنسَ بصمة الحضور',
    AttendanceEventType.exit =>
      isEn ? "Don't forget to punch out" : 'لا تنسَ بصمة الانصراف',
  };

  String get actionPromptAr => actionPrompt(isEn: false);

  String toJson() => name;

  static AttendanceEventType fromJson(String? value) {
    return AttendanceEventType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AttendanceEventType.enter,
    );
  }
}

/// حالة سجل البصمة.
enum AttendanceStatus { pending, confirmed, dismissed }

extension AttendanceStatusX on AttendanceStatus {
  String get labelAr => switch (this) {
    AttendanceStatus.pending => 'بانتظار التأكيد',
    AttendanceStatus.confirmed => 'تمت البصمة',
    AttendanceStatus.dismissed => 'تم التجاهل',
  };

  String label({bool isEn = false}) => switch (this) {
    AttendanceStatus.pending => isEn ? 'Pending' : 'بانتظار التأكيد',
    AttendanceStatus.confirmed => isEn ? 'Confirmed' : 'تمت البصمة',
    AttendanceStatus.dismissed => isEn ? 'Dismissed' : 'تم التجاهل',
  };

  String toJson() => name;

  static AttendanceStatus fromJson(String? value) {
    return AttendanceStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AttendanceStatus.pending,
    );
  }
}

/// جدول أيام وساعات العمل والورديات + تعيينات مدى الورديات من التقويم.
class WorkSchedule {
  final Set<int> workingDays;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;
  final int bufferMinutesBefore;
  final int bufferMinutesAfter;
  final ShiftSystem shiftSystem;
  final int firstShiftStartHour;
  final int firstShiftStartMinute;
  final Set<int> activeShiftIndices;

  /// فترة السماح بعد بداية الوردية/الدوام (بالدقائق) قبل احتساب التأخير.
  final int graceMinutes;

  /// تعيينات الورديات حسب مدى تواريخ من التقويم (آخر تعيين يغطي اليوم له الأولوية).
  final List<ShiftAssignment> calendarAssignments;

  const WorkSchedule({
    required this.workingDays,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
    this.bufferMinutesBefore = 60,
    this.bufferMinutesAfter = 90,
    this.graceMinutes = 15,
    this.shiftSystem = ShiftSystem.fixed,
    this.firstShiftStartHour = 7,
    this.firstShiftStartMinute = 0,
    this.activeShiftIndices = const {0, 1, 2},
    this.calendarAssignments = const [],
  });

  factory WorkSchedule.egyptDefault() => const WorkSchedule(
    workingDays: {
      DateTime.sunday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
    },
    startHour: 8,
    startMinute: 0,
    endHour: 17,
    endMinute: 0,
    bufferMinutesBefore: 60,
    bufferMinutesAfter: 90,
    graceMinutes: 15,
    shiftSystem: ShiftSystem.fixed,
    firstShiftStartHour: 7,
    firstShiftStartMinute: 0,
    activeShiftIndices: {0, 1, 2},
    calendarAssignments: [],
  );

  int get startMinutesOfDay => startHour * 60 + startMinute;
  int get endMinutesOfDay => endHour * 60 + endMinute;

  bool get isOvernight =>
      shiftSystem != ShiftSystem.fixed || endMinutesOfDay <= startMinutesOfDay;

  /// يبحث عن آخر تعيين تقويمي يغطي يوماً معيناً.
  ShiftAssignment? assignmentForDate(DateTime date) {
    for (var i = calendarAssignments.length - 1; i >= 0; i--) {
      final a = calendarAssignments[i];
      if (a.coversDate(date)) return a;
    }
    return null;
  }

  /// يعيد جميع نوافذ الورديات المحددة وفق النظام الحالي.
  List<ShiftWindow> getShifts() {
    if (shiftSystem == ShiftSystem.fixed) {
      final rawDuration = endMinutesOfDay > startMinutesOfDay
          ? endMinutesOfDay - startMinutesOfDay
          : (1440 - startMinutesOfDay) + endMinutesOfDay;
      return [
        ShiftWindow(
          index: 0,
          startMinutesOfDay: startMinutesOfDay,
          durationMinutes: rawDuration,
          system: ShiftSystem.fixed,
        ),
      ];
    }

    final count = shiftSystem.shiftCount;
    final duration = shiftSystem.shiftHours * 60;
    final anchor = (firstShiftStartHour * 60 + firstShiftStartMinute) % 1440;

    return List.generate(count, (i) {
      final start = (anchor + i * duration) % 1440;
      return ShiftWindow(
        index: i,
        startMinutesOfDay: start,
        durationMinutes: duration,
        system: shiftSystem,
      );
    });
  }

  List<ShiftWindow> getActiveShifts() {
    final all = getShifts();
    if (shiftSystem == ShiftSystem.fixed) return all;
    final validSelected = activeShiftIndices
        .where((i) => i >= 0 && i < all.length)
        .toSet();
    if (validSelected.isEmpty) return all;
    return all.where((s) => validSelected.contains(s.index)).toList();
  }

  bool get allShiftsSelected {
    if (shiftSystem == ShiftSystem.fixed) return true;
    final count = shiftSystem.shiftCount;
    final valid = activeShiftIndices.where((i) => i >= 0 && i < count).length;
    return valid == 0 || valid >= count;
  }

  ShiftWindow? _shiftByIndex(int index) {
    final all = getShifts();
    for (final s in all) {
      if (s.index == index) return s;
    }
    return null;
  }

  ShiftWindow? currentShiftAt(DateTime dateTime, {bool includeBuffers = false}) {
    final todayAssignment = assignmentForDate(dateTime);
    if (todayAssignment != null && todayAssignment.isDayOff) {
      // قد يكون المستخدم ما زال في تكملة شفت ليلي بدأ أمس.
      final prevDay = dateTime.subtract(const Duration(days: 1));
      final yestAssign = assignmentForDate(prevDay);
      if (yestAssign != null && !yestAssign.isDayOff) {
        final s = _shiftByIndex(yestAssign.shiftIndex);
        if (s != null &&
            s.matchesMinutes(
              nowMinutes: dateTime.hour * 60 + dateTime.minute,
              bufferBefore: includeBuffers ? bufferMinutesBefore : 0,
              bufferAfter: includeBuffers ? bufferMinutesAfter : 0,
              checkFromPreviousDay: true,
            )) {
          return s;
        }
      }
      return null;
    }

    if (todayAssignment != null && !todayAssignment.isDayOff) {
      return _shiftByIndex(todayAssignment.shiftIndex);
    }

    if (shiftSystem == ShiftSystem.fixed) {
      return isWithinSchedule(dateTime) ? getShifts().first : null;
    }

    final nowMinutes = dateTime.hour * 60 + dateTime.minute;
    final bb = includeBuffers ? bufferMinutesBefore : 0;
    final ba = includeBuffers ? bufferMinutesAfter : 0;
    final shifts = getShifts();

    int circularDistToStart(int startMin) {
      var d = (nowMinutes - startMin).abs();
      if (d > 720) d = 1440 - d;
      return d;
    }

    ShiftWindow? best;
    var bestDist = 999999;

    for (final s in shifts) {
      final matchesToday = s.matchesMinutes(
        nowMinutes: nowMinutes,
        bufferBefore: bb,
        bufferAfter: ba,
        checkFromPreviousDay: false,
      );
      final matchesPrev = s.matchesMinutes(
        nowMinutes: nowMinutes,
        bufferBefore: bb,
        bufferAfter: ba,
        checkFromPreviousDay: true,
      );
      if (matchesToday || matchesPrev) {
        final d = circularDistToStart(s.startMinutesOfDay);
        if (d < bestDist) {
          bestDist = d;
          best = s;
        }
      }
    }
    return best;
  }

  /// يتحقق من مطابقة الوقت الحالي إما مع تعيين التقويم لليوم/الأمس أو الجدول الأسبوعي.
  bool isWithinSchedule(DateTime dateTime) {
    final nowMinutes = dateTime.hour * 60 + dateTime.minute;
    final prevDay = dateTime.subtract(const Duration(days: 1));

    // 1) فحص تعيين التقويم لليوم الحالي.
    final todayAssign = assignmentForDate(dateTime);
    if (todayAssign != null) {
      if (!todayAssign.isDayOff) {
        final shift = _shiftByIndex(todayAssign.shiftIndex);
        if (shift != null &&
            shift.matchesMinutes(
              nowMinutes: nowMinutes,
              bufferBefore: bufferMinutesBefore,
              bufferAfter: bufferMinutesAfter,
              checkFromPreviousDay: false,
            )) {
          return true;
        }
      }
    } else if (workingDays.contains(dateTime.weekday)) {
      for (final shift in getActiveShifts()) {
        if (shift.matchesMinutes(
          nowMinutes: nowMinutes,
          bufferBefore: bufferMinutesBefore,
          bufferAfter: bufferMinutesAfter,
          checkFromPreviousDay: false,
        )) {
          return true;
        }
      }
    }

    // 2) فحص تكملة وردية الأمس الممتدة بعد منتصف الليل.
    final yestAssign = assignmentForDate(prevDay);
    if (yestAssign != null) {
      if (!yestAssign.isDayOff) {
        final shift = _shiftByIndex(yestAssign.shiftIndex);
        if (shift != null &&
            shift.matchesMinutes(
              nowMinutes: nowMinutes,
              bufferBefore: bufferMinutesBefore,
              bufferAfter: bufferMinutesAfter,
              checkFromPreviousDay: true,
            )) {
          return true;
        }
      }
    } else if (workingDays.contains(prevDay.weekday)) {
      for (final shift in getActiveShifts()) {
        if (shift.matchesMinutes(
          nowMinutes: nowMinutes,
          bufferBefore: bufferMinutesBefore,
          bufferAfter: bufferMinutesAfter,
          checkFromPreviousDay: true,
        )) {
          return true;
        }
      }
    }

    return false;
  }

  bool shouldTrigger(DateTime dateTime, AttendanceEventType eventType) {
    return isWithinSchedule(dateTime);
  }

  WorkSchedule copyWith({
    Set<int>? workingDays,
    int? startHour,
    int? startMinute,
    int? endHour,
    int? endMinute,
    int? bufferMinutesBefore,
    int? bufferMinutesAfter,
    int? graceMinutes,
    ShiftSystem? shiftSystem,
    int? firstShiftStartHour,
    int? firstShiftStartMinute,
    Set<int>? activeShiftIndices,
    List<ShiftAssignment>? calendarAssignments,
  }) {
    return WorkSchedule(
      workingDays: workingDays ?? this.workingDays,
      startHour: startHour ?? this.startHour,
      startMinute: startMinute ?? this.startMinute,
      endHour: endHour ?? this.endHour,
      endMinute: endMinute ?? this.endMinute,
      bufferMinutesBefore: bufferMinutesBefore ?? this.bufferMinutesBefore,
      bufferMinutesAfter: bufferMinutesAfter ?? this.bufferMinutesAfter,
      graceMinutes: graceMinutes ?? this.graceMinutes,
      shiftSystem: shiftSystem ?? this.shiftSystem,
      firstShiftStartHour: firstShiftStartHour ?? this.firstShiftStartHour,
      firstShiftStartMinute:
          firstShiftStartMinute ?? this.firstShiftStartMinute,
      activeShiftIndices: activeShiftIndices ?? this.activeShiftIndices,
      calendarAssignments: calendarAssignments ?? this.calendarAssignments,
    );
  }

  Map<String, dynamic> toMap() => {
    'workingDays': workingDays.toList()..sort(),
    'startHour': startHour,
    'startMinute': startMinute,
    'endHour': endHour,
    'endMinute': endMinute,
    'bufferMinutesBefore': bufferMinutesBefore,
    'bufferMinutesAfter': bufferMinutesAfter,
    'graceMinutes': graceMinutes,
    'shiftSystem': shiftSystem.toJson(),
    'firstShiftStartHour': firstShiftStartHour,
    'firstShiftStartMinute': firstShiftStartMinute,
    'activeShiftIndices': activeShiftIndices.toList()..sort(),
    'calendarAssignments': calendarAssignments.map((e) => e.toMap()).toList(),
  };

  factory WorkSchedule.fromMap(Map<String, dynamic> map) {
    final daysRaw = map['workingDays'];
    final days = daysRaw is List
        ? daysRaw.map((e) => (e as num).toInt()).toSet()
        : WorkSchedule.egyptDefault().workingDays;
    final activeRaw = map['activeShiftIndices'];
    final active = activeRaw is List
        ? activeRaw.map((e) => (e as num).toInt()).toSet()
        : const {0, 1, 2};
    final assignRaw = map['calendarAssignments'];
    final assignments = assignRaw is List
        ? assignRaw
              .whereType<Map<String, dynamic>>()
              .map(ShiftAssignment.fromMap)
              .toList()
        : const <ShiftAssignment>[];
    return WorkSchedule(
      workingDays: days,
      startHour: (map['startHour'] as num?)?.toInt() ?? 8,
      startMinute: (map['startMinute'] as num?)?.toInt() ?? 0,
      endHour: (map['endHour'] as num?)?.toInt() ?? 17,
      endMinute: (map['endMinute'] as num?)?.toInt() ?? 0,
      bufferMinutesBefore: (map['bufferMinutesBefore'] as num?)?.toInt() ?? 60,
      bufferMinutesAfter: (map['bufferMinutesAfter'] as num?)?.toInt() ?? 90,
      graceMinutes: (map['graceMinutes'] as num?)?.toInt() ?? 15,
      shiftSystem: ShiftSystemX.fromJson(map['shiftSystem'] as String?),
      firstShiftStartHour: (map['firstShiftStartHour'] as num?)?.toInt() ?? 7,
      firstShiftStartMinute:
          (map['firstShiftStartMinute'] as num?)?.toInt() ?? 0,
      activeShiftIndices: active,
      calendarAssignments: assignments,
    );
  }

  String toSummary({bool isEn = false}) {
    final calCount = calendarAssignments.length;
    final calSuffix = calCount > 0
        ? (isEn ? ' • $calCount range(s)' : ' • $calCount مدى')
        : '';
    if (shiftSystem == ShiftSystem.threeShifts8h) {
      final anchor = formatHourMinute12(
        firstShiftStartHour,
        firstShiftStartMinute,
        isEn: isEn,
      );
      return isEn
          ? '3×8h shifts (from $anchor$calSuffix)'
          : '3 ورديات × 8 س (من $anchor$calSuffix)';
    }
    if (shiftSystem == ShiftSystem.twoShifts12h) {
      final anchor = formatHourMinute12(
        firstShiftStartHour,
        firstShiftStartMinute,
        isEn: isEn,
      );
      return isEn
          ? '2×12h shifts (from $anchor$calSuffix)'
          : 'ورديتان × 12 س (من $anchor$calSuffix)';
    }
    final start = formatHourMinute12(startHour, startMinute, isEn: isEn);
    final end = formatHourMinute12(endHour, endMinute, isEn: isEn);
    return isEn
        ? '$start - $end (${workingDays.length}d$calSuffix)'
        : '$start - $end (${workingDays.length} أيام$calSuffix)';
  }

  String toSummaryAr() => toSummary(isEn: false);
}

/// موقع عمل (مقر رئيسي، فرع، مصنع...) يدعم الدائرة أو المضلع المخصّص (Polygon Geofence).
class WorkLocation {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final GeofenceShape shape;
  final List<GeoPoint> polygonPoints;
  final bool isEnabled;
  final bool notifyOnEnter;
  final bool notifyOnExit;
  final AlertMode enterAlertMode;
  final AlertMode exitAlertMode;
  final int repeatIntervalMinutes;
  final int maxRepeats;
  final bool useSchedule;
  final WorkSchedule? customSchedule;
  final bool currentlyInside;
  final DateTime? lastTransitionAt;

  /// اسم شبكة Wi-Fi الخاصة بالعمل (اختياري) لتحسين الدقة داخل المباني.
  final String? wifiSsid;

  const WorkLocation({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.radiusMeters = 150.0,
    this.shape = GeofenceShape.circle,
    this.polygonPoints = const [],
    this.isEnabled = true,
    this.notifyOnEnter = true,
    this.notifyOnExit = true,
    this.enterAlertMode = AlertMode.repeatingAlarm,
    this.exitAlertMode = AlertMode.repeatingAlarm,
    this.repeatIntervalMinutes = 2,
    this.maxRepeats = 10,
    this.useSchedule = true,
    this.customSchedule,
    this.currentlyInside = false,
    this.lastTransitionAt,
    this.wifiSsid,
  });

  bool get isPolygon =>
      shape == GeofenceShape.polygon && polygonPoints.length >= 3;

  WorkSchedule effectiveSchedule(WorkSchedule globalSchedule) =>
      customSchedule ?? globalSchedule;

  AlertMode alertModeFor(AttendanceEventType eventType) =>
      eventType == AttendanceEventType.enter ? enterAlertMode : exitAlertMode;

  WorkLocation copyWith({
    String? id,
    String? name,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    GeofenceShape? shape,
    List<GeoPoint>? polygonPoints,
    bool? isEnabled,
    bool? notifyOnEnter,
    bool? notifyOnExit,
    AlertMode? enterAlertMode,
    AlertMode? exitAlertMode,
    int? repeatIntervalMinutes,
    int? maxRepeats,
    bool? useSchedule,
    WorkSchedule? customSchedule,
    bool clearCustomSchedule = false,
    bool? currentlyInside,
    DateTime? lastTransitionAt,
    String? wifiSsid,
    bool clearWifiSsid = false,
  }) {
    return WorkLocation(
      id: id ?? this.id,
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      shape: shape ?? this.shape,
      polygonPoints: polygonPoints ?? this.polygonPoints,
      isEnabled: isEnabled ?? this.isEnabled,
      notifyOnEnter: notifyOnEnter ?? this.notifyOnEnter,
      notifyOnExit: notifyOnExit ?? this.notifyOnExit,
      enterAlertMode: enterAlertMode ?? this.enterAlertMode,
      exitAlertMode: exitAlertMode ?? this.exitAlertMode,
      repeatIntervalMinutes:
          repeatIntervalMinutes ?? this.repeatIntervalMinutes,
      maxRepeats: maxRepeats ?? this.maxRepeats,
      useSchedule: useSchedule ?? this.useSchedule,
      customSchedule: clearCustomSchedule
          ? null
          : (customSchedule ?? this.customSchedule),
      currentlyInside: currentlyInside ?? this.currentlyInside,
      lastTransitionAt: lastTransitionAt ?? this.lastTransitionAt,
      wifiSsid: clearWifiSsid ? null : (wifiSsid ?? this.wifiSsid),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'radiusMeters': radiusMeters,
    'shape': shape.toJson(),
    'polygonPoints': polygonPoints.map((p) => p.toMap()).toList(),
    'isEnabled': isEnabled,
    'notifyOnEnter': notifyOnEnter,
    'notifyOnExit': notifyOnExit,
    'enterAlertMode': enterAlertMode.toJson(),
    'exitAlertMode': exitAlertMode.toJson(),
    'repeatIntervalMinutes': repeatIntervalMinutes,
    'maxRepeats': maxRepeats,
    'useSchedule': useSchedule,
    'customSchedule': customSchedule?.toMap(),
    'currentlyInside': currentlyInside,
    'lastTransitionAt': lastTransitionAt?.toIso8601String(),
    'wifiSsid': wifiSsid,
  };

  factory WorkLocation.fromMap(Map<String, dynamic> map) {
    final polyRaw = map['polygonPoints'];
    final poly = polyRaw is List
        ? polyRaw
              .whereType<Map<String, dynamic>>()
              .map(GeoPoint.fromMap)
              .toList()
        : const <GeoPoint>[];
    return WorkLocation(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? 'موقع عمل',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 30.0444,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 31.2357,
      radiusMeters: (map['radiusMeters'] as num?)?.toDouble() ?? 150.0,
      shape: GeofenceShapeX.fromJson(map['shape'] as String?),
      polygonPoints: poly,
      isEnabled: map['isEnabled'] as bool? ?? true,
      notifyOnEnter: map['notifyOnEnter'] as bool? ?? true,
      notifyOnExit: map['notifyOnExit'] as bool? ?? true,
      enterAlertMode: AlertModeX.fromJson(map['enterAlertMode'] as String?),
      exitAlertMode: AlertModeX.fromJson(map['exitAlertMode'] as String?),
      repeatIntervalMinutes:
          (map['repeatIntervalMinutes'] as num?)?.toInt() ?? 2,
      maxRepeats: (map['maxRepeats'] as num?)?.toInt() ?? 10,
      useSchedule: map['useSchedule'] as bool? ?? true,
      customSchedule: map['customSchedule'] is Map<String, dynamic>
          ? WorkSchedule.fromMap(map['customSchedule'] as Map<String, dynamic>)
          : null,
      currentlyInside: map['currentlyInside'] as bool? ?? false,
      lastTransitionAt: map['lastTransitionAt'] != null
          ? DateTime.tryParse(map['lastTransitionAt'] as String)
          : null,
      wifiSsid: map['wifiSsid'] as String?,
    );
  }

  String toJsonString() => jsonEncode(toMap());

  factory WorkLocation.fromJsonString(String source) =>
      WorkLocation.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// سجل حضور أو انصراف محفوظ تلقائياً أو يدوياً.
class AttendanceRecord {
  final String id;
  final String locationId;
  final String locationName;
  final AttendanceEventType eventType;
  final DateTime triggeredAt;
  final DateTime? confirmedAt;
  final AttendanceStatus status;
  final double? distanceMeters;
  final bool isSimulated;
  final String? note;

  /// عدد دقائق التأخير (لبصمة الحضور فقط، بعد خصم فترة السماح).
  final int? lateMinutes;

  /// مسار صورة إثبات اختيارية محفوظة محلياً.
  final String? photoPath;

  const AttendanceRecord({
    required this.id,
    required this.locationId,
    required this.locationName,
    required this.eventType,
    required this.triggeredAt,
    this.confirmedAt,
    this.status = AttendanceStatus.pending,
    this.distanceMeters,
    this.isSimulated = false,
    this.note,
    this.lateMinutes,
    this.photoPath,
  });

  bool get isLate => lateMinutes != null && lateMinutes! > 0;

  AttendanceRecord copyWith({
    String? id,
    String? locationId,
    String? locationName,
    AttendanceEventType? eventType,
    DateTime? triggeredAt,
    DateTime? confirmedAt,
    AttendanceStatus? status,
    double? distanceMeters,
    bool? isSimulated,
    String? note,
    int? lateMinutes,
    bool clearLateMinutes = false,
    String? photoPath,
    bool clearPhoto = false,
  }) {
    return AttendanceRecord(
      id: id ?? this.id,
      locationId: locationId ?? this.locationId,
      locationName: locationName ?? this.locationName,
      eventType: eventType ?? this.eventType,
      triggeredAt: triggeredAt ?? this.triggeredAt,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      status: status ?? this.status,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      isSimulated: isSimulated ?? this.isSimulated,
      note: note ?? this.note,
      lateMinutes: clearLateMinutes ? null : (lateMinutes ?? this.lateMinutes),
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'locationId': locationId,
    'locationName': locationName,
    'eventType': eventType.toJson(),
    'triggeredAt': triggeredAt.toIso8601String(),
    'confirmedAt': confirmedAt?.toIso8601String(),
    'status': status.toJson(),
    'distanceMeters': distanceMeters,
    'isSimulated': isSimulated,
    'note': note,
    'lateMinutes': lateMinutes,
    'photoPath': photoPath,
  };

  factory AttendanceRecord.fromMap(Map<String, dynamic> map) {
    return AttendanceRecord(
      id: map['id'] as String? ?? '',
      locationId: map['locationId'] as String? ?? '',
      locationName: map['locationName'] as String? ?? 'موقع عمل',
      eventType: AttendanceEventTypeX.fromJson(map['eventType'] as String?),
      triggeredAt:
          DateTime.tryParse(map['triggeredAt'] as String? ?? '') ??
          DateTime.now(),
      confirmedAt: map['confirmedAt'] != null
          ? DateTime.tryParse(map['confirmedAt'] as String)
          : null,
      status: AttendanceStatusX.fromJson(map['status'] as String?),
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble(),
      isSimulated: map['isSimulated'] as bool? ?? false,
      note: map['note'] as String?,
      lateMinutes: (map['lateMinutes'] as num?)?.toInt(),
      photoPath: map['photoPath'] as String?,
    );
  }
}

/// تذكير نشط بانتظار أن يضغط المستخدم «تمت البصمة» أو «غفوة».
class PendingReminder {
  final String recordId;
  final String locationId;
  final String locationName;
  final AttendanceEventType eventType;
  final AlertMode alertMode;
  final int repeatIntervalMinutes;
  final DateTime startedAt;
  final DateTime? snoozedUntil;

  const PendingReminder({
    required this.recordId,
    required this.locationId,
    required this.locationName,
    required this.eventType,
    required this.alertMode,
    required this.repeatIntervalMinutes,
    required this.startedAt,
    this.snoozedUntil,
  });

  PendingReminder copyWith({DateTime? snoozedUntil, bool clearSnooze = false}) {
    return PendingReminder(
      recordId: recordId,
      locationId: locationId,
      locationName: locationName,
      eventType: eventType,
      alertMode: alertMode,
      repeatIntervalMinutes: repeatIntervalMinutes,
      startedAt: startedAt,
      snoozedUntil: clearSnooze ? null : (snoozedUntil ?? this.snoozedUntil),
    );
  }

  Map<String, dynamic> toMap() => {
    'recordId': recordId,
    'locationId': locationId,
    'locationName': locationName,
    'eventType': eventType.toJson(),
    'alertMode': alertMode.toJson(),
    'repeatIntervalMinutes': repeatIntervalMinutes,
    'startedAt': startedAt.toIso8601String(),
    'snoozedUntil': snoozedUntil?.toIso8601String(),
  };

  factory PendingReminder.fromMap(Map<String, dynamic> map) {
    return PendingReminder(
      recordId: map['recordId'] as String? ?? '',
      locationId: map['locationId'] as String? ?? '',
      locationName: map['locationName'] as String? ?? 'موقع عمل',
      eventType: AttendanceEventTypeX.fromJson(map['eventType'] as String?),
      alertMode: AlertModeX.fromJson(map['alertMode'] as String?),
      repeatIntervalMinutes:
          (map['repeatIntervalMinutes'] as num?)?.toInt() ?? 2,
      startedAt:
          DateTime.tryParse(map['startedAt'] as String? ?? '') ??
          DateTime.now(),
      snoozedUntil: map['snoozedUntil'] != null
          ? DateTime.tryParse(map['snoozedUntil'] as String)
          : null,
    );
  }
}

/// إعدادات التطبيق العامة.
class AppSettings {
  final WorkSchedule globalSchedule;
  final bool isMonitoringActive;
  final double defaultRadiusMeters;
  final double hysteresisMeters;
  final bool enableSound;
  final bool enableVibration;
  final bool darkMode;
  final bool useSystemTheme;
  final String languageCode;
  final bool appLockEnabled;
  final String? appLockPin;
  final bool useBiometrics;

  /// تشغيل خدمة مراقبة نشطة في الخلفية (Foreground Location Service على أندرويد)
  /// لضمان كشف الوصول/المغادرة فوراً حتى مع إغلاق الشاشة على هواتف سامسونج.
  final bool highAccuracyBackgroundMode;

  // --- مميزات v1.3.0 ---
  final bool skipEgyptianHolidays;
  final bool smartBatterySaver;
  final bool safetyCheckEnabled;
  final int safetyCheckMinutes;
  final String alarmToneMode; // 'alarm' | 'ringtone' | 'notification'
  final int annualLeaveTotal;
  final int casualLeaveTotal;
  final int sickLeaveTotal;
  final int annualLeaveUsed;
  final int casualLeaveUsed;
  final int sickLeaveUsed;
  final bool preShiftReminderEnabled;
  final int preShiftReminderMinutes;
  final String autoBackupInterval; // 'off' | 'daily' | 'weekly' | 'monthly'
  final String? lastAutoBackupAt;

  // --- مميزات v1.4.0 ---
  final int rotationCycleStartDay; // 1..10
  final bool rotationReverseOrder;
  final int rotationMonthsCount;
  final int rotationStartShiftIndex;
  final double hourlyRate;
  final double overtimeMultiplier;
  final double deductionMultiplier;
  final String currencySymbol;
  final bool shiftChangeReminderEnabled;
  final int shiftChangeReminderHour; // 17..23
  final bool forgotCheckoutReminderEnabled;
  final int forgotCheckoutDelayMinutes; // 15..120
  final bool commuteReminderEnabled;
  final int commuteMinutes; // 10..180

  const AppSettings({
    required this.globalSchedule,
    this.isMonitoringActive = true,
    this.defaultRadiusMeters = 150.0,
    this.hysteresisMeters = 25.0,
    this.enableSound = true,
    this.enableVibration = true,
    this.darkMode = false,
    this.useSystemTheme = true,
    this.languageCode = 'ar',
    this.appLockEnabled = false,
    this.appLockPin,
    this.useBiometrics = true,
    this.highAccuracyBackgroundMode = true,
    this.skipEgyptianHolidays = true,
    this.smartBatterySaver = true,
    this.safetyCheckEnabled = true,
    this.safetyCheckMinutes = 20,
    this.alarmToneMode = 'alarm',
    this.annualLeaveTotal = 21,
    this.casualLeaveTotal = 6,
    this.sickLeaveTotal = 0,
    this.annualLeaveUsed = 0,
    this.casualLeaveUsed = 0,
    this.sickLeaveUsed = 0,
    this.preShiftReminderEnabled = true,
    this.preShiftReminderMinutes = 10,
    this.autoBackupInterval = 'weekly',
    this.lastAutoBackupAt,
    this.rotationCycleStartDay = 2,
    this.rotationReverseOrder = false,
    this.rotationMonthsCount = 3,
    this.rotationStartShiftIndex = 0,
    this.hourlyRate = 0.0,
    this.overtimeMultiplier = 1.5,
    this.deductionMultiplier = 1.0,
    this.currencySymbol = 'ج.م',
    this.shiftChangeReminderEnabled = true,
    this.shiftChangeReminderHour = 20,
    this.forgotCheckoutReminderEnabled = true,
    this.forgotCheckoutDelayMinutes = 30,
    this.commuteReminderEnabled = false,
    this.commuteMinutes = 30,
  });

  factory AppSettings.defaults() =>
      AppSettings(globalSchedule: WorkSchedule.egyptDefault());

  bool get isEnglish => languageCode == 'en';

  AppSettings copyWith({
    WorkSchedule? globalSchedule,
    bool? isMonitoringActive,
    double? defaultRadiusMeters,
    double? hysteresisMeters,
    bool? enableSound,
    bool? enableVibration,
    bool? darkMode,
    bool? useSystemTheme,
    String? languageCode,
    bool? appLockEnabled,
    String? appLockPin,
    bool clearAppLockPin = false,
    bool? useBiometrics,
    bool? highAccuracyBackgroundMode,
    bool? skipEgyptianHolidays,
    bool? smartBatterySaver,
    bool? safetyCheckEnabled,
    int? safetyCheckMinutes,
    String? alarmToneMode,
    int? annualLeaveTotal,
    int? casualLeaveTotal,
    int? sickLeaveTotal,
    int? annualLeaveUsed,
    int? casualLeaveUsed,
    int? sickLeaveUsed,
    bool? preShiftReminderEnabled,
    int? preShiftReminderMinutes,
    String? autoBackupInterval,
    String? lastAutoBackupAt,
    int? rotationCycleStartDay,
    bool? rotationReverseOrder,
    int? rotationMonthsCount,
    int? rotationStartShiftIndex,
    double? hourlyRate,
    double? overtimeMultiplier,
    double? deductionMultiplier,
    String? currencySymbol,
    bool? shiftChangeReminderEnabled,
    int? shiftChangeReminderHour,
    bool? forgotCheckoutReminderEnabled,
    int? forgotCheckoutDelayMinutes,
    bool? commuteReminderEnabled,
    int? commuteMinutes,
  }) {
    return AppSettings(
      globalSchedule: globalSchedule ?? this.globalSchedule,
      isMonitoringActive: isMonitoringActive ?? this.isMonitoringActive,
      defaultRadiusMeters: defaultRadiusMeters ?? this.defaultRadiusMeters,
      hysteresisMeters: hysteresisMeters ?? this.hysteresisMeters,
      enableSound: enableSound ?? this.enableSound,
      enableVibration: enableVibration ?? this.enableVibration,
      darkMode: darkMode ?? this.darkMode,
      useSystemTheme: useSystemTheme ?? this.useSystemTheme,
      languageCode: languageCode ?? this.languageCode,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockPin: clearAppLockPin ? null : (appLockPin ?? this.appLockPin),
      useBiometrics: useBiometrics ?? this.useBiometrics,
      highAccuracyBackgroundMode:
          highAccuracyBackgroundMode ?? this.highAccuracyBackgroundMode,
      skipEgyptianHolidays: skipEgyptianHolidays ?? this.skipEgyptianHolidays,
      smartBatterySaver: smartBatterySaver ?? this.smartBatterySaver,
      safetyCheckEnabled: safetyCheckEnabled ?? this.safetyCheckEnabled,
      safetyCheckMinutes: safetyCheckMinutes ?? this.safetyCheckMinutes,
      alarmToneMode: alarmToneMode ?? this.alarmToneMode,
      annualLeaveTotal: annualLeaveTotal ?? this.annualLeaveTotal,
      casualLeaveTotal: casualLeaveTotal ?? this.casualLeaveTotal,
      sickLeaveTotal: sickLeaveTotal ?? this.sickLeaveTotal,
      annualLeaveUsed: annualLeaveUsed ?? this.annualLeaveUsed,
      casualLeaveUsed: casualLeaveUsed ?? this.casualLeaveUsed,
      sickLeaveUsed: sickLeaveUsed ?? this.sickLeaveUsed,
      preShiftReminderEnabled:
          preShiftReminderEnabled ?? this.preShiftReminderEnabled,
      preShiftReminderMinutes:
          preShiftReminderMinutes ?? this.preShiftReminderMinutes,
      autoBackupInterval: autoBackupInterval ?? this.autoBackupInterval,
      lastAutoBackupAt: lastAutoBackupAt ?? this.lastAutoBackupAt,
      rotationCycleStartDay:
          rotationCycleStartDay ?? this.rotationCycleStartDay,
      rotationReverseOrder: rotationReverseOrder ?? this.rotationReverseOrder,
      rotationMonthsCount: rotationMonthsCount ?? this.rotationMonthsCount,
      rotationStartShiftIndex:
          rotationStartShiftIndex ?? this.rotationStartShiftIndex,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      overtimeMultiplier: overtimeMultiplier ?? this.overtimeMultiplier,
      deductionMultiplier: deductionMultiplier ?? this.deductionMultiplier,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      shiftChangeReminderEnabled:
          shiftChangeReminderEnabled ?? this.shiftChangeReminderEnabled,
      shiftChangeReminderHour:
          shiftChangeReminderHour ?? this.shiftChangeReminderHour,
      forgotCheckoutReminderEnabled:
          forgotCheckoutReminderEnabled ?? this.forgotCheckoutReminderEnabled,
      forgotCheckoutDelayMinutes:
          forgotCheckoutDelayMinutes ?? this.forgotCheckoutDelayMinutes,
      commuteReminderEnabled:
          commuteReminderEnabled ?? this.commuteReminderEnabled,
      commuteMinutes: commuteMinutes ?? this.commuteMinutes,
    );
  }

  Map<String, dynamic> toMap() => {
    'globalSchedule': globalSchedule.toMap(),
    'isMonitoringActive': isMonitoringActive,
    'defaultRadiusMeters': defaultRadiusMeters,
    'hysteresisMeters': hysteresisMeters,
    'enableSound': enableSound,
    'enableVibration': enableVibration,
    'darkMode': darkMode,
    'useSystemTheme': useSystemTheme,
    'languageCode': languageCode,
    'appLockEnabled': appLockEnabled,
    'appLockPin': appLockPin,
    'useBiometrics': useBiometrics,
    'highAccuracyBackgroundMode': highAccuracyBackgroundMode,
    'skipEgyptianHolidays': skipEgyptianHolidays,
    'smartBatterySaver': smartBatterySaver,
    'safetyCheckEnabled': safetyCheckEnabled,
    'safetyCheckMinutes': safetyCheckMinutes,
    'alarmToneMode': alarmToneMode,
    'annualLeaveTotal': annualLeaveTotal,
    'casualLeaveTotal': casualLeaveTotal,
    'sickLeaveTotal': sickLeaveTotal,
    'annualLeaveUsed': annualLeaveUsed,
    'casualLeaveUsed': casualLeaveUsed,
    'sickLeaveUsed': sickLeaveUsed,
    'preShiftReminderEnabled': preShiftReminderEnabled,
    'preShiftReminderMinutes': preShiftReminderMinutes,
    'autoBackupInterval': autoBackupInterval,
    'lastAutoBackupAt': lastAutoBackupAt,
    'rotationCycleStartDay': rotationCycleStartDay,
    'rotationReverseOrder': rotationReverseOrder,
    'rotationMonthsCount': rotationMonthsCount,
    'rotationStartShiftIndex': rotationStartShiftIndex,
    'hourlyRate': hourlyRate,
    'overtimeMultiplier': overtimeMultiplier,
    'deductionMultiplier': deductionMultiplier,
    'currencySymbol': currencySymbol,
    'shiftChangeReminderEnabled': shiftChangeReminderEnabled,
    'shiftChangeReminderHour': shiftChangeReminderHour,
    'forgotCheckoutReminderEnabled': forgotCheckoutReminderEnabled,
    'forgotCheckoutDelayMinutes': forgotCheckoutDelayMinutes,
    'commuteReminderEnabled': commuteReminderEnabled,
    'commuteMinutes': commuteMinutes,
  };

  factory AppSettings.fromMap(Map<String, dynamic> map) {
    return AppSettings(
      globalSchedule: map['globalSchedule'] is Map<String, dynamic>
          ? WorkSchedule.fromMap(map['globalSchedule'] as Map<String, dynamic>)
          : WorkSchedule.egyptDefault(),
      isMonitoringActive: map['isMonitoringActive'] as bool? ?? true,
      defaultRadiusMeters:
          (map['defaultRadiusMeters'] as num?)?.toDouble() ?? 150.0,
      hysteresisMeters: (map['hysteresisMeters'] as num?)?.toDouble() ?? 25.0,
      enableSound: map['enableSound'] as bool? ?? true,
      enableVibration: map['enableVibration'] as bool? ?? true,
      darkMode: map['darkMode'] as bool? ?? false,
      useSystemTheme: map['useSystemTheme'] as bool? ?? true,
      languageCode: map['languageCode'] as String? ?? 'ar',
      appLockEnabled: map['appLockEnabled'] as bool? ?? false,
      appLockPin: map['appLockPin'] as String?,
      useBiometrics: map['useBiometrics'] as bool? ?? true,
      highAccuracyBackgroundMode:
          map['highAccuracyBackgroundMode'] as bool? ?? true,
      skipEgyptianHolidays: map['skipEgyptianHolidays'] as bool? ?? true,
      smartBatterySaver: map['smartBatterySaver'] as bool? ?? true,
      safetyCheckEnabled: map['safetyCheckEnabled'] as bool? ?? true,
      safetyCheckMinutes: (map['safetyCheckMinutes'] as num?)?.toInt() ?? 20,
      alarmToneMode: map['alarmToneMode'] as String? ?? 'alarm',
      annualLeaveTotal: (map['annualLeaveTotal'] as num?)?.toInt() ?? 21,
      casualLeaveTotal: (map['casualLeaveTotal'] as num?)?.toInt() ?? 6,
      sickLeaveTotal: (map['sickLeaveTotal'] as num?)?.toInt() ?? 0,
      annualLeaveUsed: (map['annualLeaveUsed'] as num?)?.toInt() ?? 0,
      casualLeaveUsed: (map['casualLeaveUsed'] as num?)?.toInt() ?? 0,
      sickLeaveUsed: (map['sickLeaveUsed'] as num?)?.toInt() ?? 0,
      preShiftReminderEnabled:
          map['preShiftReminderEnabled'] as bool? ?? true,
      preShiftReminderMinutes:
          (map['preShiftReminderMinutes'] as num?)?.toInt() ?? 10,
      autoBackupInterval: map['autoBackupInterval'] as String? ?? 'weekly',
      lastAutoBackupAt: map['lastAutoBackupAt'] as String?,
      rotationCycleStartDay:
          ((map['rotationCycleStartDay'] as num?)?.toInt() ?? 2).clamp(1, 10),
      rotationReverseOrder: map['rotationReverseOrder'] as bool? ?? false,
      rotationMonthsCount:
          ((map['rotationMonthsCount'] as num?)?.toInt() ?? 3).clamp(1, 12),
      rotationStartShiftIndex:
          (map['rotationStartShiftIndex'] as num?)?.toInt() ?? 0,
      hourlyRate: (map['hourlyRate'] as num?)?.toDouble() ?? 0.0,
      overtimeMultiplier:
          (map['overtimeMultiplier'] as num?)?.toDouble() ?? 1.5,
      deductionMultiplier:
          (map['deductionMultiplier'] as num?)?.toDouble() ?? 1.0,
      currencySymbol: map['currencySymbol'] as String? ?? 'ج.م',
      shiftChangeReminderEnabled:
          map['shiftChangeReminderEnabled'] as bool? ?? true,
      shiftChangeReminderHour:
          ((map['shiftChangeReminderHour'] as num?)?.toInt() ?? 20).clamp(
            12,
            23,
          ),
      forgotCheckoutReminderEnabled:
          map['forgotCheckoutReminderEnabled'] as bool? ?? true,
      forgotCheckoutDelayMinutes:
          ((map['forgotCheckoutDelayMinutes'] as num?)?.toInt() ?? 30).clamp(
            5,
            180,
          ),
      commuteReminderEnabled: map['commuteReminderEnabled'] as bool? ?? false,
      commuteMinutes:
          ((map['commuteMinutes'] as num?)?.toInt() ?? 30).clamp(5, 180),
    );
  }
}
