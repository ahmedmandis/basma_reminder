import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../utils/formatters.dart';

/// تصدير سجل الحضور والانصراف إلى ملف CSV بترميز UTF-8 مع BOM ليدعم العربية والإنجليزية في Excel.
class ExportService {
  static String buildCsv(List<AttendanceRecord> records, {bool isEn = false}) {
    final buffer = StringBuffer();
    buffer.write('\uFEFF');
    buffer.writeln(
      isEn
          ? 'Date,Time,Location,Event,Status,Confirmed At,Late (min),Distance (m),Simulated,Notes'
          : 'التاريخ,الوقت,الموقع,نوع الحدث,الحالة,وقت تأكيد البصمة,دقائق التأخير,المسافة (متر),محاكاة,ملاحظات',
    );

    final sorted = [...records]
      ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

    for (final r in sorted) {
      final date = formatIsoDateKey(r.triggeredAt);
      final time = formatTime12(r.triggeredAt, isEn: isEn);
      final confirmTime = r.confirmedAt != null
          ? formatTime12(r.confirmedAt!, isEn: isEn)
          : '-';
      final late = (r.lateMinutes != null && r.lateMinutes! > 0)
          ? r.lateMinutes.toString()
          : '0';
      final dist = r.distanceMeters != null
          ? r.distanceMeters!.round().toString()
          : '-';
      final sim = r.isSimulated ? (isEn ? 'Yes' : 'نعم') : (isEn ? 'No' : 'لا');
      final note = r.note ?? '';

      buffer.writeln(
        [
          _escape(date),
          _escape(time),
          _escape(r.locationName),
          _escape(r.eventType.shortLabel(isEn: isEn)),
          _escape(r.status.label(isEn: isEn)),
          _escape(confirmTime),
          _escape(late),
          _escape(dist),
          _escape(sim),
          _escape(note),
        ].join(','),
      );
    }

    return buffer.toString();
  }

  static String _escape(String value) {
    final cleaned = value.replaceAll('"', '""');
    if (cleaned.contains(',') ||
        cleaned.contains('"') ||
        cleaned.contains('\n')) {
      return '"$cleaned"';
    }
    return cleaned;
  }

  static Future<void> exportAndShare(
    List<AttendanceRecord> records, {
    bool isEn = false,
  }) async {
    final csv = buildCsv(records, isEn: isEn);
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final fileName = isEn
        ? 'basmati_log_${now.year}_${now.month.toString().padLeft(2, '0')}.csv'
        : 'سجل_البصمة_${now.year}_${now.month.toString().padLeft(2, '0')}.csv';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(csv, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: isEn
            ? 'Attendance Log - Basmati App'
            : 'سجل الحضور والانصراف - تطبيق بصمتي',
        text: isEn
            ? 'Attendance report (${records.length} records)'
            : 'تقرير الحضور والانصراف (${records.length} سجل)',
      ),
    );
  }
}
