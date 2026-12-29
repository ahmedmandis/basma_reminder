import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// مسؤول عن حفظ واسترجاع بيانات التطبيق في الذاكرة المحلية.
/// يدعم إعادة التحميل (`reload`) لمزامنة التعديلات التي تحدث من معزول الخلفية (Background Isolate).
class StorageService {
  static const String _locationsKey = 'basma_work_locations_v1';
  static const String _recordsKey = 'basma_attendance_records_v1';
  static const String _settingsKey = 'basma_app_settings_v1';
  static const String _pendingReminderKey = 'basma_pending_reminder_v1';

  final SharedPreferences _prefs;

  StorageService(this._prefs);

  static Future<StorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return StorageService(prefs);
  }

  Future<void> reload() => _prefs.reload();

  // --- مواقع العمل ---
  List<WorkLocation> loadLocations() {
    final raw = _prefs.getString(_locationsKey);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(WorkLocation.fromMap)
        .toList();
  }

  Future<void> saveLocations(List<WorkLocation> locations) async {
    final encoded = jsonEncode(locations.map((e) => e.toMap()).toList());
    await _prefs.setString(_locationsKey, encoded);
  }

  // --- سجل الحضور والانصراف ---
  List<AttendanceRecord> loadRecords() {
    final raw = _prefs.getString(_recordsKey);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    final list = decoded
        .whereType<Map<String, dynamic>>()
        .map(AttendanceRecord.fromMap)
        .toList();
    list.sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
    return list;
  }

  Future<void> saveRecords(List<AttendanceRecord> records) async {
    final encoded = jsonEncode(records.map((e) => e.toMap()).toList());
    await _prefs.setString(_recordsKey, encoded);
  }

  Future<void> upsertRecord(AttendanceRecord record) async {
    final records = loadRecords();
    final idx = records.indexWhere((r) => r.id == record.id);
    if (idx >= 0) {
      records[idx] = record;
    } else {
      records.insert(0, record);
    }
    await saveRecords(records);
  }

  // --- الإعدادات العامة ---
  AppSettings loadSettings() {
    final raw = _prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return AppSettings.defaults();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return AppSettings.fromMap(decoded);
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_settingsKey, jsonEncode(settings.toMap()));
  }

  // --- التذكير النشط ---
  PendingReminder? loadPendingReminder() {
    final raw = _prefs.getString(_pendingReminderKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return PendingReminder.fromMap(decoded);
  }

  Future<void> savePendingReminder(PendingReminder? reminder) async {
    if (reminder == null) {
      await _prefs.remove(_pendingReminderKey);
    } else {
      await _prefs.setString(
        _pendingReminderKey,
        jsonEncode(reminder.toMap()),
      );
    }
  }

  // --- سجل تشخيص الإشعارات والسياج الجغرافي (آخر 30 حدثاً) ---
  static const String _diagLogKey = 'basma_diag_logs_v1';

  List<String> loadDiagLogs() {
    return _prefs.getStringList(_diagLogKey) ?? const [];
  }

  Future<void> addDiagLog(String message) async {
    final now = DateTime.now();
    final ts =
        '${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final current = [...loadDiagLogs()];
    current.insert(0, '[$ts] $message');
    if (current.length > 30) {
      current.removeRange(30, current.length);
    }
    await _prefs.setStringList(_diagLogKey, current);
  }

  Future<void> clearDiagLogs() async {
    await _prefs.remove(_diagLogKey);
  }
}
