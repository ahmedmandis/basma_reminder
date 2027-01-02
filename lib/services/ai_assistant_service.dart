import 'dart:math' as math;

import '../models/models.dart';
import '../utils/formatters.dart';
import 'app_controller.dart';
import 'egypt_holidays.dart';

class AiInsightsReport {
  final int healthScore; // 0..100
  final int monthLateCount;
  final int monthLateMinutes;
  final Duration monthWorked;
  final Duration weekWorked;
  final String? avgArrivalText;
  final String? worstWeekdayName;
  final int recommendedLeaveEarlierMin;
  final List<String> tips;
  final int prevMonthLateCount;
  final int prevMonthLateMinutes;
  final int prevMonthHealthScore;
  final int healthScoreDelta;
  final String? monthTrendSummary;

  const AiInsightsReport({
    required this.healthScore,
    required this.monthLateCount,
    required this.monthLateMinutes,
    required this.monthWorked,
    required this.weekWorked,
    this.avgArrivalText,
    this.worstWeekdayName,
    this.recommendedLeaveEarlierMin = 0,
    this.tips = const [],
    this.prevMonthLateCount = 0,
    this.prevMonthLateMinutes = 0,
    this.prevMonthHealthScore = 0,
    this.healthScoreDelta = 0,
    this.monthTrendSummary,
  });
}

class AiReply {
  final String text;
  final bool actionExecuted;

  const AiReply(this.text, {this.actionExecuted = false});
}

/// محرك ذكاء اصطناعي محلي (On-Device Smart AI) يعمل بالكامل بدون إنترنت أو مفاتيح API.
/// يحلّل عادات الحضور والتأخير، يقدّم تنبؤات وتوصيات، ويفهم الأوامر اليومية بالعربية والإنجليزية.
class AiAssistantService {
  static List<String> quickPrompts({required bool isEn}) => isEn
      ? const [
          'My late summary this month?',
          'How many hours did I work?',
          'When should I leave tomorrow?',
          'My leave balance?',
          'Upcoming holidays?',
          'Check alert health',
        ]
      : const [
          'تأخيري الشهر ده كام؟',
          'اشتغلت كام ساعة؟',
          'أتحرك إمتى عشان مأتأخرش؟',
          'رصيد إجازاتي كام؟',
          'الإجازات الرسمية الجاية؟',
          'فحص حالة الإشعارات',
        ];

  static String _weekdayName(int weekday, {required bool isEn}) {
    const ar = {
      1: 'الإثنين',
      2: 'الثلاثاء',
      3: 'الأربعاء',
      4: 'الخميس',
      5: 'الجمعة',
      6: 'السبت',
      7: 'الأحد',
    };
    const en = {
      1: 'Monday',
      2: 'Tuesday',
      3: 'Wednesday',
      4: 'Thursday',
      5: 'Friday',
      6: 'Saturday',
      7: 'Sunday',
    };
    return (isEn ? en[weekday] : ar[weekday]) ?? '';
  }

  static Duration _sumWorkedDuration(List<AttendanceRecord> recs) {
    final byDay = <String, List<AttendanceRecord>>{};
    for (final r in recs) {
      if (r.isSimulated) continue;
      byDay.putIfAbsent(formatIsoDateKey(r.triggeredAt), () => []).add(r);
    }
    var total = Duration.zero;
    for (final dayList in byDay.values) {
      final enters = dayList
          .where((r) => r.eventType == AttendanceEventType.enter)
          .toList()
        ..sort((a, b) => a.triggeredAt.compareTo(b.triggeredAt));
      final exits = dayList
          .where((r) => r.eventType == AttendanceEventType.exit)
          .toList()
        ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
      if (enters.isNotEmpty && exits.isNotEmpty) {
        final diff = exits.first.triggeredAt.difference(
          enters.first.triggeredAt,
        );
        if (!diff.isNegative && diff.inHours <= 18) {
          total += diff;
        }
      }
    }
    return total;
  }

  static AiInsightsReport generateInsights({
    required List<AttendanceRecord> records,
    required AppSettings settings,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final isEn = settings.isEnglish;
    final realRecords = records.where((r) => !r.isSimulated).toList();
    final monthRecs = realRecords
        .where(
          (r) =>
              r.triggeredAt.year == now.year &&
              r.triggeredAt.month == now.month,
        )
        .toList();
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 6));
    final weekRecs = realRecords
        .where((r) => !r.triggeredAt.isBefore(weekStart))
        .toList();

    final enters = monthRecs
        .where((r) => r.eventType == AttendanceEventType.enter)
        .toList();
    final lateEnters = enters.where((r) => r.isLate).toList();
    final monthLateMinutes = lateEnters.fold<int>(
      0,
      (sum, r) => sum + (r.lateMinutes ?? 0),
    );
    final pendingCount = monthRecs
        .where((r) => r.status == AttendanceStatus.pending)
        .length;

    // متوسط وقت الحضور (بالدقائق منذ منتصف الليل).
    String? avgArrivalText;
    if (enters.isNotEmpty) {
      final avgMin = (enters
                  .map((r) => r.triggeredAt.hour * 60 + r.triggeredAt.minute)
                  .reduce((a, b) => a + b) /
              enters.length)
          .round();
      avgArrivalText = formatHourMinute12(
        (avgMin ~/ 60) % 24,
        avgMin % 60,
        isEn: isEn,
      );
    }

    // اكتشاف أكثر يوم يتكرر فيه التأخير.
    final lateByWeekday = <int, int>{};
    for (final r in lateEnters) {
      lateByWeekday[r.triggeredAt.weekday] =
          (lateByWeekday[r.triggeredAt.weekday] ?? 0) + (r.lateMinutes ?? 0);
    }
    String? worstWeekdayName;
    if (lateByWeekday.isNotEmpty) {
      final worst = lateByWeekday.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      worstWeekdayName = _weekdayName(worst.key, isEn: isEn);
    }

    // حساب توصية التحرك أبكر بناءً على الشريحة العليا من التأخيرات.
    var leaveEarlier = 0;
    if (lateEnters.isNotEmpty) {
      final mins = lateEnters.map((r) => r.lateMinutes ?? 0).toList()..sort();
      final p75 = mins[((mins.length - 1) * 0.75).round()];
      leaveEarlier = math.min(60, ((p75 + 4) ~/ 5) * 5);
    }

    // درجة الالتزام (0..100).
    var score = 100;
    score -= math.min(45, lateEnters.length * 7 + (monthLateMinutes ~/ 15));
    score -= math.min(20, pendingCount * 5);
    score = score.clamp(15, 100);

    final tips = <String>[];
    if (lateEnters.isEmpty && enters.isNotEmpty) {
      tips.add(
        isEn
            ? 'Perfect punctuality this month! Keep your routine steady.'
            : 'التزام ممتاز هذا الشهر بدون أي تأخير! استمر على نفس النظام.',
      );
    } else if (leaveEarlier > 0) {
      tips.add(
        isEn
            ? 'Leaving ~$leaveEarlier min earlier could eliminate most late arrivals.'
            : 'التحرك أبدر بحوالي $leaveEarlier دقيقة سيمنع أغلب حالات التأخير.',
      );
    }
    if (worstWeekdayName != null) {
      tips.add(
        isEn
            ? '$worstWeekdayName has your highest late minutes this month.'
            : 'يوم $worstWeekdayName هو أكثر يوم سجّلت فيه تأخيراً هذا الشهر.',
      );
    }
    if (pendingCount > 0) {
      tips.add(
        isEn
            ? 'You have $pendingCount unconfirmed punch(es) — confirm them in History.'
            : 'لديك $pendingCount بصمة غير مؤكدة — راجعها في السجل.',
      );
    }

    // فحص شذوذ عدم تسجيل انصراف الأمس.
    final yesterday = now.subtract(const Duration(days: 1));
    final yKey = formatIsoDateKey(yesterday);
    final yRecs = realRecords
        .where((r) => formatIsoDateKey(r.triggeredAt) == yKey)
        .toList();
    final yHasEnter = yRecs.any(
      (r) => r.eventType == AttendanceEventType.enter,
    );
    final yHasExit = yRecs.any((r) => r.eventType == AttendanceEventType.exit);
    if (yHasEnter && !yHasExit) {
      tips.add(
        isEn
            ? 'Yesterday has a check-in without a check-out punch.'
            : 'أمس مسجّل فيه حضور بدون بصمة انصراف — تقدر تضيفها يدوياً.',
      );
    }

    final annualLeft = math.max(
      0,
      settings.annualLeaveTotal - settings.annualLeaveUsed,
    );
    if (annualLeft <= 3) {
      tips.add(
        isEn
            ? 'Low annual leave balance: $annualLeft day(s) remaining.'
            : 'تنبيه: رصيد الإجازة السنوية المتبقي منخفض ($annualLeft أيام).',
      );
    }

    // مقارنة الالتزام بالشهر السابق.
    final prevMonthDate = DateTime(now.year, now.month - 1, 1);
    final prevMonthRecs = realRecords
        .where(
          (r) =>
              r.triggeredAt.year == prevMonthDate.year &&
              r.triggeredAt.month == prevMonthDate.month,
        )
        .toList();
    final prevEnters = prevMonthRecs
        .where((r) => r.eventType == AttendanceEventType.enter)
        .toList();
    final prevLateEnters = prevEnters.where((r) => r.isLate).toList();
    final prevLateMinutes = prevLateEnters.fold<int>(
      0,
      (sum, r) => sum + (r.lateMinutes ?? 0),
    );
    final prevPendingCount = prevMonthRecs
        .where((r) => r.status == AttendanceStatus.pending)
        .length;
    var prevScore = 100;
    if (prevEnters.isNotEmpty) {
      prevScore -= math.min(
        45,
        prevLateEnters.length * 7 + (prevLateMinutes ~/ 15),
      );
      prevScore -= math.min(20, prevPendingCount * 5);
      prevScore = prevScore.clamp(15, 100);
    }
    final delta = prevEnters.isNotEmpty ? (score - prevScore) : 0;
    String? trendSummary;
    if (prevEnters.isNotEmpty) {
      if (delta > 0) {
        trendSummary = isEn
            ? '↑ +$delta pts vs last month (${prevLateMinutes}m late last mo)'
            : '↑ أفضل من الشهر الماضي بـ +$delta نقطة (تأخير السابق: $prevLateMinutes د)';
      } else if (delta < 0) {
        trendSummary = isEn
            ? '↓ $delta pts vs last month (${prevLateMinutes}m late last mo)'
            : '↓ أقل من الشهر الماضي بـ ${delta.abs()} نقطة (تأخير السابق: $prevLateMinutes د)';
      } else {
        trendSummary = isEn
            ? '→ Same score as last month ($prevScore/100)'
            : '→ نفس مستوى الشهر الماضي ($prevScore/100)';
      }
    }

    return AiInsightsReport(
      healthScore: score,
      monthLateCount: lateEnters.length,
      monthLateMinutes: monthLateMinutes,
      monthWorked: _sumWorkedDuration(monthRecs),
      weekWorked: _sumWorkedDuration(weekRecs),
      avgArrivalText: avgArrivalText,
      worstWeekdayName: worstWeekdayName,
      recommendedLeaveEarlierMin: leaveEarlier,
      tips: tips,
      prevMonthLateCount: prevLateEnters.length,
      prevMonthLateMinutes: prevLateMinutes,
      prevMonthHealthScore: prevEnters.isNotEmpty ? prevScore : 0,
      healthScoreDelta: delta,
      monthTrendSummary: trendSummary,
    );
  }

  static Future<AiReply> answerQuery(
    String rawQuery,
    AppController controller,
  ) async {
    final q = rawQuery.trim().toLowerCase();
    final s = controller.settings;
    final isEn = s.isEnglish;
    final report = generateInsights(
      records: controller.records,
      settings: s,
    );

    bool hasAny(List<String> words) => words.any(q.contains);

    // 1) أوامر تنفيذية: إجازة اليوم / بكرة
    if (hasAny(['بكرة اجازة', 'بكره اجازة', 'بكرة إجازة', 'بكره إجازة', 'tomorrow off', 'tomorrow leave'])) {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      await controller.markDateAsLeave(tomorrow, leaveType: 'annual');
      return AiReply(
        isEn
            ? 'Done! Tomorrow (${formatDate(tomorrow, isEn: true)}) is marked as Leave and alerts are paused.'
            : 'تمام! تم تسجيل بكرة (${formatDate(tomorrow, isEn: false)}) كإجازة وإيقاف تنبيهات البصمة وخصمها من الرصيد السنوي ✓',
        actionExecuted: true,
      );
    }
    if (hasAny(['النهاردة اجازة', 'النهارده اجازة', 'اليوم اجازة', 'إجازة اليوم', 'today off', 'today leave'])) {
      if (!controller.isDayOffToday) {
        await controller.toggleDayOffToday();
      }
      return AiReply(
        isEn
            ? 'Done! Today is marked as Day Off and alerts are paused.'
            : 'تمام! تم تفعيل «إجازة اليوم» وإيقاف تنبيهات البصمة لليوم ✓',
        actionExecuted: true,
      );
    }

    // 2) تحليل التأخير
    if (hasAny(['تأخير', 'تاخير', 'متأخر', 'متاخر', 'late', 'delay'])) {
      if (report.monthLateCount == 0) {
        return AiReply(
          isEn
              ? 'Great news! 0 late arrivals this month.\nAttendance Score: ${report.healthScore}/100'
              : 'ممتاز جداً! مفيش أي تأخير مسجّل الشهر ده 🎉\nدرجة التزامك: ${report.healthScore}/100',
        );
      }
      final dayPart = report.worstWeekdayName != null
          ? (isEn
                ? '\n• Most late day: ${report.worstWeekdayName}'
                : '\n• أكثر يوم تأخير: ${report.worstWeekdayName}')
          : '';
      final trendPart = report.monthTrendSummary != null
          ? '\n• ${report.monthTrendSummary}'
          : '';
      return AiReply(
        isEn
            ? 'Late summary this month:\n• Late days: ${report.monthLateCount}\n• Total late: ${report.monthLateMinutes} min$dayPart$trendPart\n• Tip: leave ${report.recommendedLeaveEarlierMin} min earlier.\n• Score: ${report.healthScore}/100'
            : 'ملخص تأخيرك هذا الشهر:\n• عدد مرات التأخير: ${report.monthLateCount}\n• إجمالي الدقائق: ${report.monthLateMinutes} دقيقة$dayPart$trendPart\n• التوصية الذكية: تحرّك أبدر ${report.recommendedLeaveEarlierMin} دقيقة.\n• درجة التزامك: ${report.healthScore}/100',
      );
    }

    // 2.5) مقارنة بالشهر الماضي
    if (hasAny(['مقارن', 'الشهر الماضي', 'اللي فات', 'السابق', 'compare', 'last month', 'trend'])) {
      if (report.monthTrendSummary == null) {
        return AiReply(
          isEn
              ? 'Not enough data from last month yet to compare. Current score: ${report.healthScore}/100.'
              : 'مفيش بيانات كافية من الشهر اللي فات للمقارنة حالياً. درجة التزامك الحالية: ${report.healthScore}/100.',
        );
      }
      return AiReply(
        isEn
            ? 'Month-over-month comparison:\n• This month score: ${report.healthScore}/100 (${report.monthLateMinutes}m late)\n• Last month score: ${report.prevMonthHealthScore}/100 (${report.prevMonthLateMinutes}m late)\n• ${report.monthTrendSummary}'
            : 'مقارنة التزامك بالشهر اللي فات:\n• الشهر الحالي: ${report.healthScore}/100 (تأخير ${report.monthLateMinutes} د)\n• الشهر الماضي: ${report.prevMonthHealthScore}/100 (تأخير ${report.prevMonthLateMinutes} د)\n• ${report.monthTrendSummary}',
      );
    }

    // 3) ساعات العمل
    if (hasAny(['ساعات', 'ساعة', 'اشتغلت', 'دوام', 'hour', 'worked', 'work time'])) {
      return AiReply(
        isEn
            ? 'Worked hours summary:\n• Last 7 days: ${formatDuration(report.weekWorked, isEn: true)}\n• This month: ${formatDuration(report.monthWorked, isEn: true)}'
            : 'ملخص ساعات عملك:\n• آخر 7 أيام: ${formatDuration(report.weekWorked, isEn: false)}\n• هذا الشهر: ${formatDuration(report.monthWorked, isEn: false)}',
      );
    }

    // 4) رصيد الإجازات
    if (hasAny(['رصيد', 'اجازاتي', 'إجازاتي', 'سنوي', 'عارضة', 'leave', 'balance'])) {
      final annualLeft = math.max(0, s.annualLeaveTotal - s.annualLeaveUsed);
      final casualLeft = math.max(0, s.casualLeaveTotal - s.casualLeaveUsed);
      return AiReply(
        isEn
            ? 'Your leave balance:\n• Annual: $annualLeft / ${s.annualLeaveTotal} days left\n• Casual: $casualLeft / ${s.casualLeaveTotal} days left\n• Sick used: ${s.sickLeaveUsed} day(s)'
            : 'رصيد إجازاتك الحالي:\n• السنوية: متبقي $annualLeft من ${s.annualLeaveTotal} يوم\n• العارضة: متبقي $casualLeft من ${s.casualLeaveTotal} يوم\n• المرضية المستخدمة: ${s.sickLeaveUsed} يوم',
      );
    }

    // 5) الإجازات الرسمية في مصر
    if (hasAny(['رسمية', 'عيد', 'عطلة', 'holiday', 'egypt'])) {
      final next = EgyptHolidays.upcoming(limit: 4);
      if (next.isEmpty) {
        return AiReply(
          isEn
              ? 'No upcoming holidays listed.'
              : 'لا توجد إجازات رسمية قريبة في القائمة الحالية.',
        );
      }
      final lines = next
          .map(
            (h) =>
                '• ${formatDate(h.date, isEn: isEn)} — ${h.name(isEn: isEn)}',
          )
          .join('\n');
      final status = s.skipEgyptianHolidays
          ? (isEn
                ? 'Auto-skip is ON ✓'
                : 'الإيقاف التلقائي للتنبيهات مفعّل ✓')
          : (isEn
                ? 'Auto-skip is OFF (enable in Settings)'
                : 'الإيقاف التلقائي متوقف (تقدر تفعّله من الإعدادات)');
      return AiReply(
        isEn
            ? 'Upcoming Egypt Official Holidays:\n$lines\n\n$status'
            : 'الإجازات الرسمية القادمة في مصر:\n$lines\n\n$status',
      );
    }

    // 6) فحص حالة الإشعارات والسياج
    if (hasAny(['اشعار', 'إشعار', 'سياج', 'مش شغال', 'حالة', 'فحص', 'diagnostic', 'health', 'alert', 'status'])) {
      final p = controller.permissions;
      final issues = <String>[];
      if (!p.locationAlways) {
        issues.add(
          isEn
              ? 'Background Location is not "Allow all the time"'
              : 'صلاحية الموقع ليست «السماح دائماً»',
        );
      }
      if (!p.notifications) {
        issues.add(
          isEn ? 'Notifications are disabled' : 'الإشعارات غير مفعّلة',
        );
      }
      if (!p.batteryOptimizationIgnored) {
        issues.add(
          isEn
              ? 'Battery is not set to Unrestricted'
              : 'البطارية ليست على وضع «غير مقيّدة»',
        );
      }
      if (!p.exactAlarm) {
        issues.add(
          isEn
              ? 'Exact Alarms permission is missing'
              : 'صلاحية المنبهات الدقيقة غير مفعّلة',
        );
      }
      final runningText = controller.isBackgroundServiceRunning
          ? (isEn ? 'ON ✓' : 'تعمل ✓')
          : (isEn ? 'OFF' : 'متوقفة');
      final lastDist = controller.nativeStatus.lastDistance;
      final distLine = lastDist != null
          ? (isEn
                ? '\n• Last distance: ${lastDist.round()}m'
                : '\n• آخر مسافة مرصودة: ${lastDist.round()} متر')
          : '';
      if (issues.isEmpty) {
        return AiReply(
          isEn
              ? 'All permissions look great ✓\n• Native monitor: $runningText$distLine\n• OS Geofences: ${controller.registeredGeofenceCount ?? "-"}'
              : 'كل الصلاحيات ممتازة ✓\n• الخدمة الأصلية بالخلفية: $runningText$distLine\n• المسجّل بالنظام: ${controller.registeredGeofenceCount ?? "-"} موقع',
        );
      }
      final list = issues.map((e) => '• $e').join('\n');
      return AiReply(
        isEn
            ? 'Found ${issues.length} issue(s):\n$list\n• Native monitor: $runningText$distLine'
            : 'تم رصد ${issues.length} ملاحظة:\n$list\n• الخدمة الأصلية بالخلفية: $runningText$distLine',
      );
    }

    // 7) نصيحة موعد الخروج
    if (hasAny(['امتى', 'إمتى', 'اتحرك', 'أتحرك', 'نصيحة', 'اقتراح', 'leave time', 'advice', 'tip'])) {
      final tipsText = report.tips.isEmpty
          ? (isEn ? 'Your schedule looks steady!' : 'مواعيدك مستقرة وممتازة!')
          : report.tips.map((t) => '• $t').join('\n');
      final avgLine = report.avgArrivalText != null
          ? (isEn
                ? '\n• Avg arrival: ${report.avgArrivalText}'
                : '\n• متوسط وصولك: ${report.avgArrivalText}')
          : '';
      return AiReply(
        isEn
            ? 'Smart AI Insights (Score ${report.healthScore}/100):$avgLine\n$tipsText'
            : 'تحليلي الذكي ليك (درجة الالتزام ${report.healthScore}/100):$avgLine\n$tipsText',
      );
    }

    // رد افتراضي ذكي
    final defaultTips = report.tips.isNotEmpty
        ? '\n\n${report.tips.first}'
        : '';
    return AiReply(
      isEn
          ? 'I\'m Basmati Smart AI (offline & private). Ask me about your late minutes, worked hours, leave balance, Egypt holidays, or alert health — or say "tomorrow off"!$defaultTips'
          : 'أنا مساعد بصمتي الذكي (يعمل بدون إنترنت وبخصوصية كاملة). اسألني عن التأخير، ساعات العمل، رصيد الإجازات، الإجازات الرسمية، فحص الإشعارات، أو اكتب «بكرة إجازة»!$defaultTips',
    );
  }
}
