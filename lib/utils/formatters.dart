/// أيام الأسبوع بترقيم Dart ISO (1=الإثنين .. 7=الأحد).
const List<({int weekday, String ar, String arShort, String en, String enShort})>
appWeekdays = [
  (
    weekday: DateTime.saturday,
    ar: 'السبت',
    arShort: 'سبت',
    en: 'Saturday',
    enShort: 'Sat',
  ),
  (
    weekday: DateTime.sunday,
    ar: 'الأحد',
    arShort: 'أحد',
    en: 'Sunday',
    enShort: 'Sun',
  ),
  (
    weekday: DateTime.monday,
    ar: 'الإثنين',
    arShort: 'إثن',
    en: 'Monday',
    enShort: 'Mon',
  ),
  (
    weekday: DateTime.tuesday,
    ar: 'الثلاثاء',
    arShort: 'ثلا',
    en: 'Tuesday',
    enShort: 'Tue',
  ),
  (
    weekday: DateTime.wednesday,
    ar: 'الأربعاء',
    arShort: 'أرب',
    en: 'Wednesday',
    enShort: 'Wed',
  ),
  (
    weekday: DateTime.thursday,
    ar: 'الخميس',
    arShort: 'خمي',
    en: 'Thursday',
    enShort: 'Thu',
  ),
  (
    weekday: DateTime.friday,
    ar: 'الجمعة',
    arShort: 'جمع',
    en: 'Friday',
    enShort: 'Fri',
  ),
];

/// توافق خلفي مع الكود السابق.
const List<({int weekday, String label, String shortLabel})> arabicWeekdays = [
  (weekday: DateTime.saturday, label: 'السبت', shortLabel: 'سبت'),
  (weekday: DateTime.sunday, label: 'الأحد', shortLabel: 'أحد'),
  (weekday: DateTime.monday, label: 'الإثنين', shortLabel: 'إثن'),
  (weekday: DateTime.tuesday, label: 'الثلاثاء', shortLabel: 'ثلا'),
  (weekday: DateTime.wednesday, label: 'الأربعاء', shortLabel: 'أرب'),
  (weekday: DateTime.thursday, label: 'الخميس', shortLabel: 'خمي'),
  (weekday: DateTime.friday, label: 'الجمعة', shortLabel: 'جمع'),
];

String formatDistance(double meters, {bool isEn = false}) {
  if (meters < 1000) {
    return isEn ? '${meters.round()} m' : '${meters.round()} م';
  }
  return isEn
      ? '${(meters / 1000).toStringAsFixed(2)} km'
      : '${(meters / 1000).toStringAsFixed(2)} كم';
}

String formatDistanceAr(double meters) => formatDistance(meters, isEn: false);

String formatTime12(DateTime dt, {bool isEn = false}) =>
    formatHourMinute12(dt.hour, dt.minute, isEn: isEn);

String formatTime12Ar(DateTime dt) => formatTime12(dt, isEn: false);

String formatHourMinute12(int hour24, int minute, {bool isEn = false}) {
  final h = hour24 % 24;
  final isPm = h >= 12;
  final hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
  final min = minute.toString().padLeft(2, '0');
  if (isEn) {
    return '$hour12:$min ${isPm ? 'PM' : 'AM'}';
  }
  return '$hour12:$min ${isPm ? 'م' : 'ص'}';
}

String formatHourMinute12Ar(int hour24, int minute) =>
    formatHourMinute12(hour24, minute, isEn: false);

String formatDate(DateTime dt, {bool isEn = false}) {
  const monthsAr = [
    '',
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  const monthsEn = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  const daysAr = [
    '',
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  const daysEn = [
    '',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  if (isEn) {
    return '${daysEn[dt.weekday]}, ${monthsEn[dt.month]} ${dt.day}, ${dt.year}';
  }
  return '${daysAr[dt.weekday]}، ${dt.day} ${monthsAr[dt.month]} ${dt.year}';
}

String formatDateAr(DateTime dt) => formatDate(dt, isEn: false);

String formatMonthTitle(DateTime dt, {bool isEn = false}) {
  const monthsAr = [
    '',
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  const monthsEn = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${isEn ? monthsEn[dt.month] : monthsAr[dt.month]} ${dt.year}';
}

String formatDuration(Duration d, {bool isEn = false}) {
  final totalMinutes = d.inMinutes;
  if (totalMinutes < 1) return isEn ? '< 1 min' : 'أقل من دقيقة';
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (isEn) {
    if (hours == 0) return '${minutes}m';
    if (minutes == 0) return '${hours}h';
    return '${hours}h ${minutes}m';
  }
  if (hours == 0) return '$minutes د';
  if (minutes == 0) return '$hours س';
  return '$hours س و $minutes د';
}

String formatDurationAr(Duration d) => formatDuration(d, isEn: false);

String formatIsoDateKey(DateTime dt) =>
    '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
