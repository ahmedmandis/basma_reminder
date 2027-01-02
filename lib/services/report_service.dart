import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../utils/formatters.dart';

/// ملخص الحضور الشهري مع حساب ساعات العمل والإضافي (Overtime) والخصومات التقديرية.
class MonthlyReportSummary {
  final int year;
  final int month;
  final int workDays;
  final int confirmedCount;
  final int pendingCount;
  final int lateCount;
  final int lateMinutes;
  final int missingCheckoutDays;
  final int dayOffDays;
  final Duration totalWorked;
  final Duration expectedDuration;
  final Duration overtimeDuration;
  final double punctualityPercent;
  final double overtimePay;
  final double lateDeduction;
  final double netAdjustment;
  final String currencySymbol;
  final bool hasRate;

  const MonthlyReportSummary({
    required this.year,
    required this.month,
    required this.workDays,
    required this.confirmedCount,
    required this.pendingCount,
    required this.lateCount,
    required this.lateMinutes,
    required this.missingCheckoutDays,
    required this.dayOffDays,
    required this.totalWorked,
    required this.expectedDuration,
    required this.overtimeDuration,
    required this.punctualityPercent,
    required this.overtimePay,
    required this.lateDeduction,
    required this.netAdjustment,
    required this.currencySymbol,
    required this.hasRate,
  });
}

/// خدمة التقارير الشهرية، حساب الأوفر تايم والخصومات، تصدير PDF عربي/إنجليزي، وتصدير جدول الورديات `.ics`.
class ReportService {
  static const MethodChannel _pdfChannel = MethodChannel(
    'com.basma.reminder/pdf',
  );

  static double _expectedHoursForDay(WorkSchedule schedule, DateTime day) {
    final assign = schedule.assignmentForDate(day);
    if (assign != null) {
      if (assign.isDayOff) return 0;
      if (schedule.shiftSystem == ShiftSystem.threeShifts8h) return 8;
      if (schedule.shiftSystem == ShiftSystem.twoShifts12h) return 12;
      final fixed = schedule.getShifts().first;
      return fixed.durationMinutes / 60.0;
    }
    if (schedule.shiftSystem == ShiftSystem.threeShifts8h) return 8;
    if (schedule.shiftSystem == ShiftSystem.twoShifts12h) return 12;
    final fixed = schedule.getShifts().first;
    return fixed.durationMinutes / 60.0;
  }

  /// يحسب ملخص شهر كامل شاملاً ساعات العمل، الإضافي (Overtime)، التأخيرات، والتقدير المالي.
  static MonthlyReportSummary buildMonthlySummary({
    required List<AttendanceRecord> records,
    required AppSettings settings,
    required int year,
    required int month,
  }) {
    final monthRecs = records
        .where(
          (r) =>
              !r.isSimulated &&
              r.triggeredAt.year == year &&
              r.triggeredAt.month == month,
        )
        .toList();

    final byDay = <String, List<AttendanceRecord>>{};
    for (final r in monthRecs) {
      byDay.putIfAbsent(formatIsoDateKey(r.triggeredAt), () => []).add(r);
    }

    var totalWorked = Duration.zero;
    var expectedMinutes = 0;
    var overtimeMinutes = 0;
    var missingCheckoutDays = 0;

    for (final entry in byDay.entries) {
      final list = entry.value;
      final enters = list
          .where((r) => r.eventType == AttendanceEventType.enter)
          .toList()
        ..sort((a, b) => a.triggeredAt.compareTo(b.triggeredAt));
      final exits = list
          .where((r) => r.eventType == AttendanceEventType.exit)
          .toList()
        ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

      if (enters.isNotEmpty && exits.isEmpty) {
        missingCheckoutDays++;
      }

      if (enters.isNotEmpty && exits.isNotEmpty) {
        final diff = exits.first.triggeredAt.difference(
          enters.first.triggeredAt,
        );
        if (!diff.isNegative && diff.inHours <= 18) {
          totalWorked += diff;
          final dayDate = enters.first.triggeredAt;
          final expMin = (_expectedHoursForDay(
            settings.globalSchedule,
            dayDate,
          ) * 60).round();
          expectedMinutes += expMin;
          final extra = diff.inMinutes - expMin;
          if (extra > 15) {
            overtimeMinutes += extra;
          }
        }
      }
    }

    final enters = monthRecs
        .where((r) => r.eventType == AttendanceEventType.enter)
        .toList();
    final lateEnters = enters.where((r) => r.isLate).toList();
    final lateMinutes = lateEnters.fold<int>(
      0,
      (sum, r) => sum + (r.lateMinutes ?? 0),
    );
    final confirmedCount = monthRecs
        .where((r) => r.status == AttendanceStatus.confirmed)
        .length;
    final pendingCount = monthRecs
        .where((r) => r.status == AttendanceStatus.pending)
        .length;

    // عدد أيام الإجازة المسجلة في التقويم خلال هذا الشهر.
    final daysInMonth = DateTime(year, month + 1, 0).day;
    var dayOffDays = 0;
    for (var d = 1; d <= daysInMonth; d++) {
      final a = settings.globalSchedule.assignmentForDate(
        DateTime(year, month, d),
      );
      if (a != null && a.isDayOff) dayOffDays++;
    }

    final punctualityPercent = enters.isEmpty
        ? 100.0
        : (((enters.length - lateEnters.length) / enters.length) * 100.0).clamp(
            0.0,
            100.0,
          );

    final hasRate = settings.hourlyRate > 0;
    final overtimePay = hasRate
        ? (overtimeMinutes / 60.0) *
              settings.hourlyRate *
              settings.overtimeMultiplier
        : 0.0;
    final lateDeduction = hasRate
        ? (lateMinutes / 60.0) *
              settings.hourlyRate *
              settings.deductionMultiplier
        : 0.0;

    return MonthlyReportSummary(
      year: year,
      month: month,
      workDays: byDay.length,
      confirmedCount: confirmedCount,
      pendingCount: pendingCount,
      lateCount: lateEnters.length,
      lateMinutes: lateMinutes,
      missingCheckoutDays: missingCheckoutDays,
      dayOffDays: dayOffDays,
      totalWorked: totalWorked,
      expectedDuration: Duration(minutes: expectedMinutes),
      overtimeDuration: Duration(minutes: overtimeMinutes),
      punctualityPercent: punctualityPercent,
      overtimePay: overtimePay,
      lateDeduction: lateDeduction,
      netAdjustment: overtimePay - lateDeduction,
      currencySymbol: settings.currencySymbol,
      hasRate: hasRate,
    );
  }

  /// يبني ملف تقويم iCalendar (.ics) متوافق مع Google Calendar وApple Calendar وOutlook.
  static String buildShiftIcsCalendar({
    required WorkSchedule schedule,
    bool isEn = false,
  }) {
    final buf = StringBuffer();
    buf.writeln('BEGIN:VCALENDAR');
    buf.writeln('VERSION:2.0');
    buf.writeln('PRODID:-//Basmati//Shift Schedule//AR');
    buf.writeln('CALSCALE:GREGORIAN');
    buf.writeln('METHOD:PUBLISH');
    buf.writeln(
      'X-WR-CALNAME:${isEn ? 'Basmati Shift Schedule' : 'جدول ورديات بصمتي'}',
    );

    final isTwo = schedule.shiftSystem == ShiftSystem.twoShifts12h;
    final allShifts = schedule.getShifts();
    final nowStamp = _icsUtcTimestamp(DateTime.now().toUtc());

    String ymdCompact(DateTime d) =>
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

    for (final a in schedule.calendarAssignments) {
      final start = a.normalizedStart;
      // في iCalendar، تاريخ النهاية للأحداث اليومية (VALUE=DATE) غير شامل لآخر يوم، فنضيف يوماً واحداً.
      final endExclusive = a.normalizedEnd.add(const Duration(days: 1));
      String summary;
      String description;

      if (a.isDayOff) {
        summary = isEn ? 'Day Off' : 'إجازة';
        description = isEn
            ? 'Basmati scheduled day off'
            : 'يوم إجازة مجدول من تطبيق بصمتي';
      } else {
        final sh = allShifts.firstWhere(
          (w) => w.index == a.shiftIndex,
          orElse: () => allShifts.first,
        );
        final name = isTwo
            ? (a.shiftIndex == 0
                  ? (isEn ? 'Day Shift' : 'وردية نهارية')
                  : (isEn ? 'Night Shift' : 'وردية ليلية'))
            : sh.shortName(isEn: isEn);
        summary = '${isEn ? 'Shift' : 'وردية'}: $name (${sh.timeRange(isEn: isEn)})';
        description = a.isSwapped
            ? (isEn
                  ? 'Swapped with ${a.swappedWith ?? 'colleague'}'
                  : 'تم التبديل مع ${a.swappedWith ?? 'زميل'}')
            : (isEn ? 'Basmati shift schedule' : 'جدول ورديات بصمتي');
      }

      buf.writeln('BEGIN:VEVENT');
      buf.writeln('UID:${a.id}@basmati.app');
      buf.writeln('DTSTAMP:$nowStamp');
      buf.writeln('DTSTART;VALUE=DATE:${ymdCompact(start)}');
      buf.writeln('DTEND;VALUE=DATE:${ymdCompact(endExclusive)}');
      buf.writeln('SUMMARY:${_icsEscape(summary)}');
      buf.writeln('DESCRIPTION:${_icsEscape(description)}');
      buf.writeln('END:VEVENT');
    }

    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  static String _icsUtcTimestamp(DateTime dt) =>
      '${dt.year}'
      '${dt.month.toString().padLeft(2, '0')}'
      '${dt.day.toString().padLeft(2, '0')}T'
      '${dt.hour.toString().padLeft(2, '0')}'
      '${dt.minute.toString().padLeft(2, '0')}'
      '${dt.second.toString().padLeft(2, '0')}Z';

  static String _icsEscape(String text) => text
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\n', '\\n');

  static Future<void> shareShiftIcsCalendar({
    required WorkSchedule schedule,
    bool isEn = false,
  }) async {
    final ics = buildShiftIcsCalendar(schedule: schedule, isEn: isEn);
    final dir = await getTemporaryDirectory();
    final fileName = isEn ? 'basmati_shifts.ics' : 'جدول_ورديات_بصمتي.ics';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(ics, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/calendar')],
        subject: isEn
            ? 'Shift Schedule - Basmati App'
            : 'جدول الورديات - تطبيق بصمتي',
        text: isEn
            ? 'Import this .ics file into Google Calendar or Apple Calendar.'
            : 'افتح الملف لإضافة جدول الورديات مباشرة إلى Google Calendar.',
      ),
    );
  }

  /// يولّد ملف PDF احترافي جاهز للطباعة ومشاركة واتساب عبر محرّك Android PdfDocument الأصلي (دعم عربي RTL مثالي بدون مكتبات خارجية).
  static Future<void> exportAndSharePdf({
    required MonthlyReportSummary summary,
    required List<AttendanceRecord> records,
    required AppSettings settings,
  }) async {
    final isEn = settings.isEnglish;
    final dir = await getTemporaryDirectory();
    final monthStr = summary.month.toString().padLeft(2, '0');
    final fileName = isEn
        ? 'basmati_report_${summary.year}_$monthStr.pdf'
        : 'تقرير_بصمتي_${summary.year}_$monthStr.pdf';
    final outputPath = '${dir.path}/$fileName';

    final sorted = [...records]
      ..sort((a, b) => a.triggeredAt.compareTo(b.triggeredAt));

    final rows = sorted
        .map(
          (r) => <String, String>{
            'date': formatIsoDateKey(r.triggeredAt),
            'time': formatTime12(r.triggeredAt, isEn: isEn),
            'event': r.eventType.shortLabel(isEn: isEn),
            'location': r.locationName,
            'late': (r.lateMinutes != null && r.lateMinutes! > 0)
                ? '${r.lateMinutes} ${isEn ? 'm' : 'د'}'
                : '-',
            'status': r.status.label(isEn: isEn),
          },
        )
        .toList();

    final monthTitle = formatMonthTitle(
      DateTime(summary.year, summary.month),
      isEn: isEn,
    );

    final payload = <String, dynamic>{
      'outputPath': outputPath,
      'isEn': isEn,
      'title': isEn
          ? 'Basmati — Monthly Attendance Report'
          : 'بصمتي — تقرير الحضور الشهري',
      'subtitle': monthTitle,
      'generatedAt': formatDate(DateTime.now(), isEn: isEn),
      'kpis': [
        {
          'label': isEn ? 'Work Days' : 'أيام العمل',
          'value': '${summary.workDays}',
        },
        {
          'label': isEn ? 'Punctuality' : 'نسبة الالتزام',
          'value': '${summary.punctualityPercent.round()}%',
        },
        {
          'label': isEn ? 'Hours Worked' : 'ساعات العمل',
          'value': formatDuration(summary.totalWorked, isEn: isEn),
        },
        {
          'label': isEn ? 'Overtime' : 'الإضافي',
          'value': formatDuration(summary.overtimeDuration, isEn: isEn),
        },
        {
          'label': isEn ? 'Late Minutes' : 'دقائق التأخير',
          'value': '${summary.lateMinutes} ${isEn ? 'm' : 'د'}',
        },
        {
          'label': isEn ? 'Days Off' : 'أيام الإجازة',
          'value': '${summary.dayOffDays}',
        },
      ],
      'hasFinancial': summary.hasRate,
      'financialText': summary.hasRate
          ? (isEn
                ? 'Estimated Overtime: +${summary.overtimePay.toStringAsFixed(1)} ${summary.currencySymbol}   |   Late Deduction: -${summary.lateDeduction.toStringAsFixed(1)} ${summary.currencySymbol}   |   Net: ${summary.netAdjustment >= 0 ? '+' : ''}${summary.netAdjustment.toStringAsFixed(1)} ${summary.currencySymbol}'
                : 'الإضافي التقديري: +${summary.overtimePay.toStringAsFixed(1)} ${summary.currencySymbol}   |   خصم التأخير: -${summary.lateDeduction.toStringAsFixed(1)} ${summary.currencySymbol}   |   الصافي: ${summary.netAdjustment >= 0 ? '+' : ''}${summary.netAdjustment.toStringAsFixed(1)} ${summary.currencySymbol}')
          : '',
      'rows': rows,
    };

    final generatedPath = await _pdfChannel.invokeMethod<String>(
      'generateMonthlyPdf',
      payload,
    );
    final finalPath = generatedPath ?? outputPath;

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(finalPath, mimeType: 'application/pdf')],
        subject: isEn
            ? 'Attendance Report ($monthTitle) - Basmati'
            : 'تقرير الحضور ($monthTitle) - بصمتي',
        text: isEn
            ? 'Monthly attendance PDF report ($monthTitle)'
            : 'تقرير الحضور والانصراف بصيغة PDF لشهر $monthTitle',
      ),
    );
  }
}
