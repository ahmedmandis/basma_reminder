import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';

/// نسخ احتياطي واستعادة كاملة لبيانات التطبيق في ملف JSON واحد (بدون الحاجة لحساب أو Firebase).
class BackupData {
  final int version;
  final DateTime exportedAt;
  final List<WorkLocation> locations;
  final List<AttendanceRecord> records;
  final AppSettings settings;

  const BackupData({
    required this.version,
    required this.exportedAt,
    required this.locations,
    required this.records,
    required this.settings,
  });

  Map<String, dynamic> toMap() => {
    'app': 'basma_reminder',
    'version': version,
    'exportedAt': exportedAt.toIso8601String(),
    'locations': locations.map((e) => e.toMap()).toList(),
    'records': records.map((e) => e.toMap()).toList(),
    'settings': settings.toMap(),
  };

  factory BackupData.fromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid backup JSON format');
    }
    if (decoded['app'] != null && decoded['app'] != 'basma_reminder') {
      throw const FormatException('Not a Basmati backup file');
    }
    final locsRaw = decoded['locations'];
    final recsRaw = decoded['records'];
    final settingsRaw = decoded['settings'];

    return BackupData(
      version: (decoded['version'] as num?)?.toInt() ?? 1,
      exportedAt:
          DateTime.tryParse(decoded['exportedAt'] as String? ?? '') ??
          DateTime.now(),
      locations: locsRaw is List
          ? locsRaw
                .whereType<Map<String, dynamic>>()
                .map(WorkLocation.fromMap)
                .toList()
          : const [],
      records: recsRaw is List
          ? recsRaw
                .whereType<Map<String, dynamic>>()
                .map(AttendanceRecord.fromMap)
                .toList()
          : const [],
      settings: settingsRaw is Map<String, dynamic>
          ? AppSettings.fromMap(settingsRaw)
          : AppSettings.defaults(),
    );
  }
}

class BackupService {
  static String encodeBackup({
    required List<WorkLocation> locations,
    required List<AttendanceRecord> records,
    required AppSettings settings,
  }) {
    final data = BackupData(
      version: 2,
      exportedAt: DateTime.now(),
      locations: locations,
      records: records,
      settings: settings,
    );
    return const JsonEncoder.withIndent('  ').convert(data.toMap());
  }

  static Future<void> exportAndShare({
    required List<WorkLocation> locations,
    required List<AttendanceRecord> records,
    required AppSettings settings,
    required bool isEn,
  }) async {
    final json = encodeBackup(
      locations: locations,
      records: records,
      settings: settings,
    );
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/basmati_backup_$stamp.json');
    await file.writeAsString(json, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: isEn ? 'Basmati Backup File' : 'نسخة احتياطية - تطبيق بصمتي',
        text: isEn
            ? 'Basmati backup (${locations.length} locations, ${records.length} records)'
            : 'نسخة احتياطية لتطبيق بصمتي (${locations.length} موقع، ${records.length} سجل)',
      ),
    );
  }

  static Future<BackupData?> pickAndReadBackup() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null) return null;

    final bytes = await picked.readAsBytes();
    final content = utf8.decode(bytes);

    return BackupData.fromJsonString(content);
  }

  /// يتحقق مما إذا حان موعد المزامنة / النسخ الاحتياطي الدوري (يومي / أسبوعي / شهري).
  static bool isAutoBackupDue({
    required String interval,
    required String? lastAutoBackupAt,
    DateTime? nowOverride,
  }) {
    final days = switch (interval) {
      'daily' => 1,
      'weekly' => 7,
      'monthly' => 30,
      _ => 0,
    };
    if (days <= 0) return false;
    if (lastAutoBackupAt == null || lastAutoBackupAt.isEmpty) return true;
    final last = DateTime.tryParse(lastAutoBackupAt);
    if (last == null) return true;
    final now = nowOverride ?? DateTime.now();
    return now.difference(last).inHours >= days * 24;
  }

  static Future<File> _autoBackupFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/basmati_auto_backup_latest.json');
  }

  static Future<DateTime> saveAutoBackupSnapshot({
    required List<WorkLocation> locations,
    required List<AttendanceRecord> records,
    required AppSettings settings,
  }) async {
    final json = encodeBackup(
      locations: locations,
      records: records,
      settings: settings,
    );
    final file = await _autoBackupFile();
    await file.writeAsString(json, flush: true);
    return DateTime.now();
  }

  static Future<BackupData?> restoreLatestAutoBackup() async {
    final file = await _autoBackupFile();
    if (!await file.exists()) return null;
    final content = await file.readAsString();
    return BackupData.fromJsonString(content);
  }
}
