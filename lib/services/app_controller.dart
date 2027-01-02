import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../utils/formatters.dart';
import 'background_geofence_service.dart';
import 'backup_service.dart';
import 'export_service.dart';
import 'geofence_engine.dart';
import 'native_monitor_service.dart';
import 'notification_service.dart';
import 'storage_service.dart';
import 'widget_service.dart';
import 'wifi_service.dart';

class PermissionStatusSnapshot {
  final bool locationWhenInUse;
  final bool locationAlways;
  final bool notifications;
  final bool exactAlarm;
  final bool batteryOptimizationIgnored;
  final bool gpsServiceEnabled;

  const PermissionStatusSnapshot({
    this.locationWhenInUse = false,
    this.locationAlways = false,
    this.notifications = false,
    this.exactAlarm = false,
    this.batteryOptimizationIgnored = false,
    this.gpsServiceEnabled = false,
  });

  bool get allCriticalGranted => locationAlways && notifications;
}

class AppController extends ChangeNotifier {
  StorageService? _storage;
  final _uuid = const Uuid();

  List<WorkLocation> _locations = [];
  List<AttendanceRecord> _records = [];
  AppSettings _settings = AppSettings.defaults();
  PendingReminder? _pendingReminder;

  Position? _currentPosition;
  String? _currentWifiSsid;
  StreamSubscription<Position>? _positionSub;
  NativeMonitorStatus _nativeStatus = const NativeMonitorStatus();
  DateTime? _lastPositionAt;
  DateTime? _lastWifiCheckAt;
  int? _registeredGeofenceCount;
  PermissionStatusSnapshot _permissions = const PermissionStatusSnapshot();
  String? _lastSyncMessage;
  bool _isBusy = false;

  AppController([this._storage]) {
    if (_storage != null) {
      _loadFromStorage();
    }
  }

  void attachStorage(StorageService storage) {
    _storage = storage;
    _loadFromStorage();
    notifyListeners();
  }

  List<WorkLocation> get locations => List.unmodifiable(_locations);
  List<AttendanceRecord> get records => List.unmodifiable(_records);
  AppSettings get settings => _settings;
  PendingReminder? get pendingReminder => _pendingReminder;
  Position? get currentPosition => _currentPosition;
  String? get currentWifiSsid => _currentWifiSsid;
  PermissionStatusSnapshot get permissions => _permissions;
  String? get lastSyncMessage => _lastSyncMessage;
  bool get isBusy => _isBusy;
  NativeMonitorStatus get nativeStatus => _nativeStatus;
  bool get isBackgroundServiceRunning => NativeMonitorService.isSupported
      ? _nativeStatus.running
      : _positionSub != null;
  DateTime? get lastPositionAt {
    final a = _nativeStatus.lastFixAt;
    final b = _lastPositionAt;
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  int? get registeredGeofenceCount => _registeredGeofenceCount;

  List<WorkLocation> get enabledLocations =>
      _locations.where((l) => l.isEnabled).toList();

  bool get isDayOffToday {
    final today = DateTime.now();
    return _settings.globalSchedule.assignmentForDate(today)?.isDayOff ?? false;
  }

  bool isConnectedToWorkWifi(WorkLocation loc) =>
      WifiService.matches(_currentWifiSsid, loc.wifiSsid);

  /// يهيّئ البيانات والخدمات بأمان بعد تشغيل الواجهة حتى لا يتوقف التطبيق عند البدء.
  Future<void> initialize() async {
    if (_storage != null) {
      try {
        _loadFromStorage();
        notifyListeners();
      } catch (e) {
        debugPrint('loadFromStorage error: $e');
      }
    }

    try {
      await NotificationService.initialize().timeout(
        const Duration(seconds: 6),
      );
      NotificationService.onForegroundAction = _handleNotificationAction;
    } catch (e) {
      debugPrint('NotificationService init error: $e');
    }

    try {
      await WidgetService.initialize().timeout(const Duration(seconds: 4));
      await _syncWidget();
    } catch (e) {
      debugPrint('WidgetService init error: $e');
    }

    try {
      await refreshPermissions().timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('refreshPermissions init error: $e');
    }

    try {
      await refreshWifiAndCheck().timeout(const Duration(seconds: 4));
    } catch (_) {}

    try {
      if (_locations.isNotEmpty) {
        await _syncNativeGeofences().timeout(const Duration(seconds: 6));
      }
    } catch (e) {
      debugPrint('syncNativeGeofences init error: $e');
    }

    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}

    try {
      await recalculateAllLateMinutes();
    } catch (_) {}

    try {
      await runAutoBackupIfDue();
    } catch (_) {}

    await _restartLocationStreamIfPermitted();
    notifyListeners();
  }

  Future<void> _syncWidget() => WidgetService.syncState(
    settings: _settings,
    records: _records,
    pending: _pendingReminder,
  );

  /// يفحص شبكة Wi-Fi الحالية للتأكد من الوصول داخل مبنى العمل حتى عند ضعف GPS.
  Future<String?> refreshWifiAndCheck() async {
    final ssid = await WifiService.getCurrentSsid();
    _currentWifiSsid = ssid;

    if (ssid != null && _settings.isMonitoringActive) {
      final now = DateTime.now();
      for (var i = 0; i < _locations.length; i++) {
        final loc = _locations[i];
        if (!loc.isEnabled || loc.currentlyInside) continue;
        if (!WifiService.matches(ssid, loc.wifiSsid)) continue;

        final updated = loc.copyWith(
          currentlyInside: true,
          lastTransitionAt: now,
        );
        _locations = [..._locations]..[i] = updated;
        await _storage?.saveLocations(_locations);

        final decision = GeofenceEngine.shouldTriggerAlert(
          location: updated,
          eventType: AttendanceEventType.enter,
          settings: _settings,
          timestamp: now,
        );
        if (decision.shouldAlert) {
          await _triggerReminderForLocation(
            location: updated,
            eventType: AttendanceEventType.enter,
            distanceMeters: 0,
            timestamp: now,
            isSimulated: false,
            note: _settings.isEnglish
                ? 'Detected via Wi-Fi ($ssid)'
                : 'تم الرصد عبر Wi-Fi ($ssid)',
          );
        }
      }
    }

    notifyListeners();
    return ssid;
  }

  /// تبديل سريع لإجازة اليوم لإيقاف تنبيهات اليوم فقط (أو إلغاء الإجازة).
  Future<void> toggleDayOffToday() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final schedule = _settings.globalSchedule;
    final existing = schedule.assignmentForDate(today);
    final list = [...schedule.calendarAssignments];

    if (existing != null && existing.isDayOff) {
      list.removeWhere((a) => a.id == existing.id);
    } else {
      list.add(
        ShiftAssignment(
          id: _uuid.v4(),
          startDate: today,
          endDate: today,
          shiftIndex: -1,
        ),
      );
      await NotificationService.cancelAllReminders();
      await NativeMonitorService.cancelNativeAlarms();
      _pendingReminder = null;
      await _storage?.savePendingReminder(null);
    }

    _settings = _settings.copyWith(
      globalSchedule: schedule.copyWith(calendarAssignments: list),
    );
    await _storage?.saveSettings(_settings);
    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}
    await _syncWidget();
    notifyListeners();
  }

  /// تسجيل إجازة (سنوية / عارضة / مرضية) ليوم محدد مع تحديث رصيد الإجازات.
  Future<void> markDateAsLeave(
    DateTime date, {
    required String leaveType, // 'annual' | 'casual' | 'sick'
  }) async {
    final day = DateTime(date.year, date.month, date.day);
    final schedule = _settings.globalSchedule;
    final existing = schedule.assignmentForDate(day);
    final list = [...schedule.calendarAssignments];
    final wasAlreadyDayOff = existing != null && existing.isDayOff;
    if (existing != null) {
      list.removeWhere((a) => a.id == existing.id);
    }
    list.add(
      ShiftAssignment(
        id: _uuid.v4(),
        startDate: day,
        endDate: day,
        shiftIndex: -1,
      ),
    );

    if (isSameDay(day, DateTime.now())) {
      await NotificationService.cancelAllReminders();
      await NativeMonitorService.cancelNativeAlarms();
      _pendingReminder = null;
      await _storage?.savePendingReminder(null);
    }

    var annualUsed = _settings.annualLeaveUsed;
    var casualUsed = _settings.casualLeaveUsed;
    var sickUsed = _settings.sickLeaveUsed;
    if (!wasAlreadyDayOff) {
      switch (leaveType) {
        case 'casual':
          casualUsed += 1;
          break;
        case 'sick':
          sickUsed += 1;
          break;
        default:
          annualUsed += 1;
      }
    }

    _settings = _settings.copyWith(
      globalSchedule: schedule.copyWith(calendarAssignments: list),
      annualLeaveUsed: annualUsed,
      casualLeaveUsed: casualUsed,
      sickLeaveUsed: sickUsed,
    );
    await _storage?.saveSettings(_settings);
    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}
    await _syncWidget();
    notifyListeners();
  }

  /// تبديل وردية يوم محدد مع زميل (Shift Swap).
  Future<void> swapShiftForDate({
    required DateTime date,
    required int newShiftIndex,
    String? swappedWith,
  }) async {
    final day = DateTime(date.year, date.month, date.day);
    final schedule = _settings.globalSchedule;
    final list = [...schedule.calendarAssignments]
      ..removeWhere((a) => a.coversDate(day) && a.dayCount == 1);
    list.add(
      ShiftAssignment(
        id: _uuid.v4(),
        startDate: day,
        endDate: day,
        shiftIndex: newShiftIndex,
        isSwapped: true,
        swappedWith: swappedWith?.trim().isEmpty == true
            ? null
            : swappedWith?.trim(),
      ),
    );
    _settings = _settings.copyWith(
      globalSchedule: schedule.copyWith(calendarAssignments: list),
    );
    await _storage?.saveSettings(_settings);
    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}
    await _syncWidget();
    notifyListeners();
  }

  /// يعيد تحميل البيانات عند عودة التطبيق للواجهة (لإظهار ما حدث في الخلفية وإعادة تسجيل السياج عند منح الصلاحية).
  Future<void> reloadFromDisk() async {
    final prevAlways = _permissions.locationAlways;
    final prevWhen = _permissions.locationWhenInUse;
    final storage = _storage;
    if (storage != null) {
      try {
        await storage.reload().timeout(const Duration(seconds: 4));
        _loadFromStorage();
      } catch (e) {
        debugPrint('reloadFromDisk error: $e');
      }
    }
    try {
      await refreshPermissions().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('refreshPermissions reload error: $e');
    }

    // إذا تم تفعيل صلاحية الموقع من إعدادات النظام وعدنا للتطبيق، نسجّل السياج ونشغّل الخدمة فوراً!
    final newlyGranted =
        (_permissions.locationAlways && !prevAlways) ||
        (_permissions.locationWhenInUse && !prevWhen);
    if ((newlyGranted || _lastSyncMessage != null) && _locations.isNotEmpty) {
      try {
        await _syncNativeGeofences().timeout(const Duration(seconds: 6));
      } catch (_) {}
      await _restartLocationStreamIfPermitted();
    } else if ((_positionSub == null ||
            (NativeMonitorService.isSupported &&
                _settings.highAccuracyBackgroundMode &&
                !_nativeStatus.running)) &&
        (_permissions.locationWhenInUse || _permissions.locationAlways) &&
        _settings.isMonitoringActive &&
        enabledLocations.isNotEmpty) {
      await _restartLocationStreamIfPermitted();
    }

    await refreshNativeStatus();
    try {
      await _syncWidget();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshNativeStatus() async {
    if (!NativeMonitorService.isSupported) return;
    _nativeStatus = await NativeMonitorService.getStatus();
    notifyListeners();
  }

  List<String> get diagLogs {
    final flutterLogs = _storage?.loadDiagLogs() ?? const [];
    final nativeLogs = _nativeStatus.logs;
    if (nativeLogs.isEmpty) return flutterLogs;
    final merged = [...nativeLogs, ...flutterLogs];
    merged.sort((a, b) => b.compareTo(a));
    return merged.length > 40 ? merged.sublist(0, 40) : merged;
  }

  Future<void> clearDiagLogs() async {
    await _storage?.clearDiagLogs();
    await NativeMonitorService.clearLogs();
    _nativeStatus = const NativeMonitorStatus();
    notifyListeners();
  }

  Future<void> refreshRegisteredGeofenceCount() async {
    final ids = await BackgroundGeofenceService.getRegisteredGeofenceIds();
    _registeredGeofenceCount = ids.length;
    await refreshNativeStatus();
  }

  Future<String?> forceResyncGeofences() async {
    await _syncNativeGeofences();
    await _restartLocationStreamIfPermitted();
    await refreshNativeStatus();
    notifyListeners();
    return _lastSyncMessage;
  }

  void _loadFromStorage() {
    final storage = _storage;
    if (storage == null) return;
    _locations = storage.loadLocations();
    _records = storage.loadRecords();
    _settings = storage.loadSettings();
    _pendingReminder = storage.loadPendingReminder();
  }

  Future<void> _handleNotificationAction(
    String actionId,
    Map<String, dynamic> payload,
  ) async {
    if (actionId == kConfirmPunchActionId) {
      await confirmPendingReminder();
    } else if (actionId == kSnooze5ActionId) {
      await snoozePendingReminder(const Duration(minutes: 5));
    } else {
      await reloadFromDisk();
    }
  }

  // --- إدارة الصلاحيات ---
  Future<void> refreshPermissions() async {
    try {
      final gpsEnabled = await Geolocator.isLocationServiceEnabled();
      final locWhen = await Permission.locationWhenInUse.isGranted;
      final locAlways = await Permission.locationAlways.isGranted;
      var notif = true;
      try {
        notif = await Permission.notification.isGranted;
      } catch (_) {}
      var exactAlarm = true;
      var batteryIgnored = true;

      if (!kIsWeb && Platform.isAndroid) {
        try {
          exactAlarm = await Permission.scheduleExactAlarm.isGranted;
        } catch (_) {}
        try {
          batteryIgnored =
              await Permission.ignoreBatteryOptimizations.isGranted;
        } catch (_) {}
      }

      _permissions = PermissionStatusSnapshot(
        locationWhenInUse: locWhen,
        locationAlways: locAlways,
        notifications: notif,
        exactAlarm: exactAlarm,
        batteryOptimizationIgnored: batteryIgnored,
        gpsServiceEnabled: gpsEnabled,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('refreshPermissions error: $e');
    }
  }

  Future<bool> requestLocationWhenInUse() async {
    final status = await Permission.locationWhenInUse.request();
    await refreshPermissions();
    if (status.isGranted) {
      await fetchCurrentPosition();
      await _restartLocationStreamIfPermitted();
      await _syncNativeGeofences();
    }
    return status.isGranted;
  }

  Future<bool> requestLocationAlways() async {
    final when = await Permission.locationWhenInUse.request();
    if (!when.isGranted) {
      await refreshPermissions();
      return false;
    }
    final always = await Permission.locationAlways.request();
    await refreshPermissions();
    if (always.isGranted) {
      await _syncNativeGeofences();
      await _restartLocationStreamIfPermitted();
    }
    return always.isGranted;
  }

  Future<void> requestNotificationsAndAlarms() async {
    await NotificationService.requestPermissions();
    await Permission.notification.request();
    if (!kIsWeb && Platform.isAndroid) {
      await Permission.scheduleExactAlarm.request();
    }
    await refreshPermissions();
  }

  Future<void> requestBatteryOptimizationExemption() async {
    if (!kIsWeb && Platform.isAndroid) {
      await Permission.ignoreBatteryOptimizations.request();
      await refreshPermissions();
    }
  }

  Future<void> openSystemSettings() async {
    await openAppSettings();
  }

  // --- GPS والمراقبة الحية ---
  Future<Position?> fetchCurrentPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      _currentPosition = pos;
      await _evaluateLivePosition(pos);
      notifyListeners();
      return pos;
    } catch (e) {
      debugPrint('fetchCurrentPosition error: $e');
      return null;
    }
  }

  Future<void> _stopLocationStream() async {
    final sub = _positionSub;
    _positionSub = null;
    await sub?.cancel();
  }

  Future<void> _restartLocationStreamIfPermitted() async {
    await _stopLocationStream();
    final hasLocPerm =
        _permissions.locationWhenInUse || _permissions.locationAlways;
    final active =
        hasLocPerm &&
        _settings.isMonitoringActive &&
        enabledLocations.isNotEmpty;

    if (NativeMonitorService.isSupported) {
      if (active && _settings.highAccuracyBackgroundMode) {
        await NativeMonitorService.start();
        _nativeStatus = await NativeMonitorService.getStatus();
      } else {
        await NativeMonitorService.stop();
        _nativeStatus = await NativeMonitorService.getStatus();
      }
    }

    if (!active) return;

    // بث خفيف للواجهة فقط أثناء فتح التطبيق (لا يحتاج foregroundNotificationConfig
    // لأن الخدمة الأصلية BasmatiMonitorService تتولى المراقبة الكاملة في الخلفية).
    try {
      _positionSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 15,
            ),
          ).listen(
            (pos) async {
              _currentPosition = pos;
              _lastPositionAt = DateTime.now();
              await _evaluateLivePosition(pos);
              notifyListeners();
            },
            onError: (Object e) {
              debugPrint('positionStream error: $e');
              _storage?.addDiagLog('خطأ بث الموقع بالواجهة: $e');
            },
          );
    } catch (e) {
      debugPrint('restartLocationStream error: $e');
    }
  }

  Future<void> _evaluateLivePosition(Position pos) async {
    final now = DateTime.now();

    // تجاهل القراءات الضعيفة (أبراج المحمول) لمنع الإشعارات المكررة داخل المبنى.
    if (pos.accuracy > 100) return;

    // مزامنة الحالة من القرص لمنع تكرار الإشعار بين السياج الأصلي وخدمة المراقبة النشطة.
    final storage = _storage;
    if (storage != null) {
      try {
        await storage.reload();
        _locations = storage.loadLocations();
        _records = storage.loadRecords();
        _settings = storage.loadSettings();
        _pendingReminder = storage.loadPendingReminder();
      } catch (_) {}
    }

    final result = GeofenceEngine.evaluatePosition(
      locations: _locations,
      latitude: pos.latitude,
      longitude: pos.longitude,
      settings: _settings,
      timestamp: now,
    );

    if (result.transitions.isNotEmpty) {
      _locations = result.updatedLocations;
      await _storage?.saveLocations(_locations);

      for (final t in result.transitions) {
        if (!t.shouldAlert) {
          await _storage?.addDiagLog(
            'تخطي إشعار ${t.eventType.shortLabelAr} (${t.location.name}): ${t.skipReason ?? "غير مسموح"}',
          );
          continue;
        }
        // لو تم تأكيد بصمة حضور لنفس الموقع خلال آخر 3 ساعات، لا نكرر التنبيه.
        if (t.eventType == AttendanceEventType.enter) {
          final confirmedRecently = _records.any(
            (r) =>
                !r.isSimulated &&
                r.locationId == t.location.id &&
                r.eventType == AttendanceEventType.enter &&
                r.status == AttendanceStatus.confirmed &&
                now.difference(r.triggeredAt).inMinutes < 180,
          );
          if (confirmedRecently) continue;
        }
        await _storage?.addDiagLog(
          'رصد حي ${t.eventType.shortLabelAr} (${t.location.name}) على بعد ${t.distanceMeters.round()}م',
        );
        await _triggerReminderForLocation(
          location: t.location,
          eventType: t.eventType,
          distanceMeters: t.distanceMeters,
          timestamp: t.timestamp,
          isSimulated: false,
        );
      }
    }

    // فحص Wi-Fi العمل دورياً كل 20 ثانية لتحسين الرصد داخل المباني المغلقة.
    final hasWifiTarget = _locations.any(
      (l) => l.isEnabled && (l.wifiSsid?.trim().isNotEmpty ?? false),
    );
    if (hasWifiTarget &&
        (_lastWifiCheckAt == null ||
            now.difference(_lastWifiCheckAt!).inSeconds >= 20)) {
      _lastWifiCheckAt = now;
      try {
        await refreshWifiAndCheck().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  double? distanceTo(WorkLocation loc) {
    final pos = _currentPosition;
    if (pos == null) return null;
    return GeofenceEngine.distanceToLocation(
      location: loc,
      latitude: pos.latitude,
      longitude: pos.longitude,
    );
  }

  Future<void> _syncNativeGeofences() async {
    final error = await BackgroundGeofenceService.syncGeofences(
      locations: _locations,
      isMonitoringActive: _settings.isMonitoringActive,
    );
    _lastSyncMessage = error;
    final ids = await BackgroundGeofenceService.getRegisteredGeofenceIds();
    _registeredGeofenceCount = ids.length;
    if (error != null) {
      await _storage?.addDiagLog('خطأ تسجيل السياج: $error');
    } else if (_settings.isMonitoringActive && enabledLocations.isNotEmpty) {
      await _storage?.addDiagLog(
        'تم تسجيل ${enabledLocations.length} موقع في نظام الخلفية (المؤكّد بالنظام: ${ids.length})',
      );
    }
  }

  // --- إدارة مواقع العمل ---
  Future<void> saveLocation(WorkLocation location) async {
    final idx = _locations.indexWhere((l) => l.id == location.id);
    if (idx >= 0) {
      _locations = [..._locations]..[idx] = location;
    } else {
      _locations = [..._locations, location];
    }
    await _storage?.saveLocations(_locations);
    await _syncNativeGeofences();
    await _restartLocationStreamIfPermitted();
    notifyListeners();
  }

  Future<void> deleteLocation(String locationId) async {
    _locations = _locations.where((l) => l.id != locationId).toList();
    await _storage?.saveLocations(_locations);
    await _syncNativeGeofences();
    await _restartLocationStreamIfPermitted();
    notifyListeners();
  }

  Future<void> toggleLocationEnabled(String locationId, bool enabled) async {
    final idx = _locations.indexWhere((l) => l.id == locationId);
    if (idx < 0) return;
    _locations = [..._locations]
      ..[idx] = _locations[idx].copyWith(isEnabled: enabled);
    await _storage?.saveLocations(_locations);
    await _syncNativeGeofences();
    await _restartLocationStreamIfPermitted();
    notifyListeners();
  }

  // --- إدارة الإعدادات ---
  Future<void> updateSettings(AppSettings newSettings) async {
    final monitoringChanged =
        newSettings.isMonitoringActive != _settings.isMonitoringActive;
    final bgModeChanged =
        newSettings.highAccuracyBackgroundMode !=
        _settings.highAccuracyBackgroundMode;
    final langChanged = newSettings.languageCode != _settings.languageCode;
    _settings = newSettings;
    await _storage?.saveSettings(_settings);
    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}
    await recalculateAllLateMinutes();
    if (monitoringChanged) {
      await _syncNativeGeofences();
    }
    if (monitoringChanged || bgModeChanged || langChanged) {
      await _restartLocationStreamIfPermitted();
    }
    notifyListeners();
  }

  // --- التذكيرات والبصمة ---
  Future<void> _triggerReminderForLocation({
    required WorkLocation location,
    required AttendanceEventType eventType,
    required double? distanceMeters,
    required DateTime timestamp,
    required bool isSimulated,
    String? note,
  }) async {
    final recordId = _uuid.v4();
    final int? lateMinutes =
        (eventType == AttendanceEventType.enter && !isSimulated)
        ? GeofenceEngine.calculateLateMinutes(
            schedule: location.effectiveSchedule(_settings.globalSchedule),
            timestamp: timestamp,
          )
        : null;

    final record = AttendanceRecord(
      id: recordId,
      locationId: location.id,
      locationName: location.name,
      eventType: eventType,
      triggeredAt: timestamp,
      status: AttendanceStatus.pending,
      distanceMeters: distanceMeters,
      isSimulated: isSimulated,
      note: note,
      lateMinutes: lateMinutes,
    );

    _records = [record, ..._records];
    await _storage?.saveRecords(_records);

    final reminder = PendingReminder(
      recordId: recordId,
      locationId: location.id,
      locationName: location.name,
      eventType: eventType,
      alertMode: location.alertModeFor(eventType),
      repeatIntervalMinutes: location.repeatIntervalMinutes,
      startedAt: timestamp,
    );
    _pendingReminder = reminder;
    await _storage?.savePendingReminder(reminder);

    await NotificationService.showPunchReminder(
      reminder: reminder,
      settings: _settings,
      maxRepeats: location.maxRepeats,
    );
    await _syncWidget();
    notifyListeners();
  }

  /// محاكاة فورية لوصول أو مغادرة لتجربة التنبيه العادي أو المنبه المتكرر بدون المشي للمكتب.
  Future<void> simulateEvent({
    required WorkLocation location,
    required AttendanceEventType eventType,
  }) async {
    final now = DateTime.now();
    final idx = _locations.indexWhere((l) => l.id == location.id);
    final updatedLoc = location.copyWith(
      currentlyInside: eventType == AttendanceEventType.enter,
      lastTransitionAt: now,
    );
    if (idx >= 0) {
      _locations = [..._locations]..[idx] = updatedLoc;
      await _storage?.saveLocations(_locations);
    }

    final simulatedDistance = eventType == AttendanceEventType.enter
        ? (location.radiusMeters * 0.4).roundToDouble()
        : (location.radiusMeters + 45).roundToDouble();

    await _triggerReminderForLocation(
      location: updatedLoc,
      eventType: eventType,
      distanceMeters: simulatedDistance,
      timestamp: now,
      isSimulated: true,
      note: _settings.isEnglish ? 'Simulation test' : 'تجربة محاكاة',
    );
  }

  /// تأكيد تنفيذ البصمة وإيقاف كل التنبيهات المتكررة فوراً.
  Future<void> confirmPendingReminder() async {
    final pending = _pendingReminder;
    await NotificationService.cancelAllReminders();
    await NativeMonitorService.cancelNativeAlarms();
    if (pending != null) {
      final now = DateTime.now();
      final idx = _records.indexWhere((r) => r.id == pending.recordId);
      if (idx >= 0) {
        _records = [..._records]
          ..[idx] = _records[idx].copyWith(
            status: AttendanceStatus.confirmed,
            confirmedAt: now,
          );
        await _storage?.saveRecords(_records);
      }
      _pendingReminder = null;
      await _storage?.savePendingReminder(null);
    }
    await _syncWidget();
    notifyListeners();
  }

  Future<void> dismissPendingReminder() async {
    final pending = _pendingReminder;
    await NotificationService.cancelAllReminders();
    await NativeMonitorService.cancelNativeAlarms();
    if (pending != null) {
      final idx = _records.indexWhere((r) => r.id == pending.recordId);
      if (idx >= 0) {
        _records = [..._records]
          ..[idx] = _records[idx].copyWith(status: AttendanceStatus.dismissed);
        await _storage?.saveRecords(_records);
      }
      _pendingReminder = null;
      await _storage?.savePendingReminder(null);
    }
    await _syncWidget();
    notifyListeners();
  }

  Future<void> snoozePendingReminder(Duration duration) async {
    final pending = _pendingReminder;
    if (pending == null) return;
    final snoozed = pending.copyWith(
      snoozedUntil: DateTime.now().add(duration),
    );
    _pendingReminder = snoozed;
    await _storage?.savePendingReminder(snoozed);
    await NotificationService.snoozeReminder(
      reminder: snoozed,
      settings: _settings,
      duration: duration,
    );
    notifyListeners();
  }

  // --- إدارة السجل ---
  Future<void> confirmRecordById(String recordId) async {
    final idx = _records.indexWhere((r) => r.id == recordId);
    if (idx < 0) return;
    _records = [..._records]
      ..[idx] = _records[idx].copyWith(
        status: AttendanceStatus.confirmed,
        confirmedAt: DateTime.now(),
      );
    await _storage?.saveRecords(_records);

    if (_pendingReminder?.recordId == recordId) {
      await NotificationService.cancelAllReminders();
      await NativeMonitorService.cancelNativeAlarms();
      _pendingReminder = null;
      await _storage?.savePendingReminder(null);
    }
    await _syncWidget();
    notifyListeners();
  }

  Future<void> addManualPunch({
    required AttendanceEventType eventType,
    WorkLocation? location,
    String? note,
    String? photoPath,
  }) async {
    final now = DateTime.now();
    final loc = location ?? (_locations.isNotEmpty ? _locations.first : null);
    final schedule = loc != null
        ? loc.effectiveSchedule(_settings.globalSchedule)
        : _settings.globalSchedule;
    final lateMinutes = eventType == AttendanceEventType.enter
        ? GeofenceEngine.calculateLateMinutes(
            schedule: schedule,
            timestamp: now,
          )
        : null;

    final record = AttendanceRecord(
      id: _uuid.v4(),
      locationId: loc?.id ?? 'manual',
      locationName:
          loc?.name ?? (_settings.isEnglish ? 'Manual' : 'تسجيل يدوي'),
      eventType: eventType,
      triggeredAt: now,
      confirmedAt: now,
      status: AttendanceStatus.confirmed,
      distanceMeters: loc != null ? distanceTo(loc) : null,
      note: note ?? (_settings.isEnglish ? 'Manual punch' : 'تسجيل يدوي'),
      lateMinutes: lateMinutes,
      photoPath: photoPath,
    );
    _records = [record, ..._records];
    await _storage?.saveRecords(_records);
    await _syncWidget();
    notifyListeners();
  }

  Future<void> deleteRecord(String recordId) async {
    _records = _records.where((r) => r.id != recordId).toList();
    await _storage?.saveRecords(_records);
    if (_pendingReminder?.recordId == recordId) {
      await NotificationService.cancelAllReminders();
      await NativeMonitorService.cancelNativeAlarms();
      _pendingReminder = null;
      await _storage?.savePendingReminder(null);
    }
    await _syncWidget();
    notifyListeners();
  }

  /// تعديل وقت البصمة (ووقت التأكيد والملاحظة والصورة والحالة) بعد تسجيلها مع إعادة حساب التأخير.
  Future<void> updateRecord({
    required String recordId,
    required DateTime triggeredAt,
    DateTime? confirmedAt,
    AttendanceStatus? status,
    AttendanceEventType? eventType,
    String? note,
    String? photoPath,
    bool clearPhoto = false,
  }) async {
    final idx = _records.indexWhere((r) => r.id == recordId);
    if (idx < 0) return;

    final existing = _records[idx];
    final nextEventType = eventType ?? existing.eventType;
    final nextStatus = status ?? existing.status;
    final nextConfirmedAt = nextStatus == AttendanceStatus.confirmed
        ? (confirmedAt ?? triggeredAt)
        : null;

    final loc = _locations
        .where((l) => l.id == existing.locationId)
        .firstOrNull;
    final schedule = loc != null
        ? loc.effectiveSchedule(_settings.globalSchedule)
        : _settings.globalSchedule;
    final nextLateMinutes =
        (nextEventType == AttendanceEventType.enter && !existing.isSimulated)
        ? GeofenceEngine.calculateLateMinutes(
            schedule: schedule,
            timestamp: triggeredAt,
          )
        : 0;

    final updated = existing.copyWith(
      triggeredAt: triggeredAt,
      confirmedAt: nextConfirmedAt,
      status: nextStatus,
      eventType: nextEventType,
      note: note,
      lateMinutes: nextLateMinutes,
      clearLateMinutes: nextLateMinutes == null,
      photoPath: photoPath,
      clearPhoto: clearPhoto,
    );

    final nextList = [..._records]..[idx] = updated;
    nextList.sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
    _records = nextList;
    await _storage?.saveRecords(_records);
    await _syncWidget();
    notifyListeners();
  }

  /// يعيد حساب دقائق التأخير لجميع بصمات الحضور الحقيقية لتصحيح أي قيم قديمة أو بعد تعديل الوردية.
  Future<void> recalculateAllLateMinutes() async {
    var changed = false;
    final nextList = _records.map((r) {
      if (r.isSimulated || r.eventType != AttendanceEventType.enter) return r;
      final loc = _locations.where((l) => l.id == r.locationId).firstOrNull;
      final schedule = loc != null
          ? loc.effectiveSchedule(_settings.globalSchedule)
          : _settings.globalSchedule;
      final recalculated = GeofenceEngine.calculateLateMinutes(
        schedule: schedule,
        timestamp: r.triggeredAt,
      );
      if (recalculated != r.lateMinutes) {
        changed = true;
        return r.copyWith(
          lateMinutes: recalculated,
          clearLateMinutes: recalculated == null,
        );
      }
      return r;
    }).toList();

    if (changed) {
      _records = nextList;
      await _storage?.saveRecords(_records);
      notifyListeners();
    }
  }

  // --- النسخ الاحتياطي والاستعادة (JSON) ---
  Future<void> exportBackupJson() async {
    _isBusy = true;
    notifyListeners();
    try {
      await BackupService.exportAndShare(
        locations: _locations,
        records: _records,
        settings: _settings,
        isEn: _settings.isEnglish,
      );
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<BackupData?> restoreBackupJson() async {
    final data = await BackupService.pickAndReadBackup();
    if (data == null) return null;

    _locations = data.locations;
    _records = data.records
      ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
    _settings = data.settings;
    _pendingReminder = null;

    await _storage?.saveLocations(_locations);
    await _storage?.saveRecords(_records);
    await _storage?.saveSettings(_settings);
    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}
    await _storage?.savePendingReminder(null);
    await _syncNativeGeofences();
    await _syncWidget();
    notifyListeners();
    return data;
  }

  /// يحفظ نسخة احتياطية تلقائية محلية عند حلول موعدها (يومي / أسبوعي / شهري).
  Future<void> runAutoBackupIfDue() async {
    if (!BackupService.isAutoBackupDue(
      interval: _settings.autoBackupInterval,
      lastAutoBackupAt: _settings.lastAutoBackupAt,
    )) {
      return;
    }
    try {
      final at = await BackupService.saveAutoBackupSnapshot(
        locations: _locations,
        records: _records,
        settings: _settings,
      );
      _settings = _settings.copyWith(lastAutoBackupAt: at.toIso8601String());
      await _storage?.saveSettings(_settings);
      await _storage?.addDiagLog(
        'تم حفظ نسخة احتياطية تلقائية (${_settings.autoBackupInterval})',
      );
      notifyListeners();
    } catch (_) {}
  }

  Future<BackupData?> restoreLatestAutoBackup() async {
    final data = await BackupService.restoreLatestAutoBackup();
    if (data == null) return null;

    _locations = data.locations;
    _records = data.records
      ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
    _settings = data.settings;
    _pendingReminder = null;

    await _storage?.saveLocations(_locations);
    await _storage?.saveRecords(_records);
    await _storage?.saveSettings(_settings);
    try {
      await NotificationService.schedulePreShiftReminders(settings: _settings);
      await NotificationService.scheduleSmartReminders(
        settings: _settings,
        records: _records,
      );
    } catch (_) {}
    await _storage?.savePendingReminder(null);
    await _syncNativeGeofences();
    await _syncWidget();
    notifyListeners();
    return data;
  }

  Future<void> scheduleTestAlarm10s() =>
      NotificationService.scheduleTestAlarm10s(settings: _settings);

  Future<void> exportRecordsCsv({
    List<AttendanceRecord>? subset,
    bool? isEn,
  }) async {
    _isBusy = true;
    notifyListeners();
    try {
      await ExportService.exportAndShare(
        subset ?? _records,
        isEn: isEn ?? _settings.isEnglish,
      );
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// ملخص بصمات اليوم (أول دخول، آخر خروج، وإجمالي الساعات).
  ({
    DateTime? firstEnter,
    DateTime? lastExit,
    Duration? workedDuration,
    int countToday,
  })
  getTodaySummary() {
    final now = DateTime.now();
    final today = _records
        .where((r) => isSameDay(r.triggeredAt, now) && !r.isSimulated)
        .toList();

    final enters =
        today.where((r) => r.eventType == AttendanceEventType.enter).toList()
          ..sort((a, b) => a.triggeredAt.compareTo(b.triggeredAt));
    final exits =
        today.where((r) => r.eventType == AttendanceEventType.exit).toList()
          ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

    final firstEnter = enters.isNotEmpty ? enters.first.triggeredAt : null;
    final lastExit = exits.isNotEmpty ? exits.first.triggeredAt : null;

    Duration? worked;
    if (firstEnter != null) {
      final endRef = (lastExit != null && lastExit.isAfter(firstEnter))
          ? lastExit
          : now;
      worked = endRef.difference(firstEnter);
    }

    return (
      firstEnter: firstEnter,
      lastExit: lastExit,
      workedDuration: worked,
      countToday: today.length,
    );
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }
}
