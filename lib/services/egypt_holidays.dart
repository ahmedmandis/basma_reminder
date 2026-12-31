import '../utils/formatters.dart';

class PublicHoliday {
  final DateTime date;
  final String nameAr;
  final String nameEn;
  final bool isIslamicLunar;

  const PublicHoliday({
    required this.date,
    required this.nameAr,
    required this.nameEn,
    this.isIslamicLunar = false,
  });

  String name({bool isEn = false}) => isEn ? nameEn : nameAr;
  String get dateKey => formatIsoDateKey(date);
}

/// تقويم الإجازات الرسمية في مصر (2026–2027) لإيقاف تنبيهات البصمة تلقائياً.
/// ملاحظة: الأعياد الإسلامية القمرية قابلة للتعديل ±1 يوم حسب الرؤية الشرعية.
class EgyptHolidays {
  static final List<PublicHoliday> all = [
    // --- 2026 ---
    PublicHoliday(
      date: DateTime(2026, 1, 7),
      nameAr: 'عيد الميلاد المجيد',
      nameEn: 'Coptic Christmas Day',
    ),
    PublicHoliday(
      date: DateTime(2026, 1, 25),
      nameAr: 'ثورة 25 يناير وعيد الشرطة',
      nameEn: 'Jan 25 Revolution & Police Day',
    ),
    PublicHoliday(
      date: DateTime(2026, 3, 20),
      nameAr: 'عيد الفطر (اليوم الأول)',
      nameEn: 'Eid al-Fitr (Day 1)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 3, 21),
      nameAr: 'عيد الفطر (اليوم الثاني)',
      nameEn: 'Eid al-Fitr (Day 2)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 3, 22),
      nameAr: 'عيد الفطر (اليوم الثالث)',
      nameEn: 'Eid al-Fitr (Day 3)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 4, 13),
      nameAr: 'شم النسيم',
      nameEn: 'Sham el-Nessim',
    ),
    PublicHoliday(
      date: DateTime(2026, 4, 25),
      nameAr: 'عيد تحرير سيناء',
      nameEn: 'Sinai Liberation Day',
    ),
    PublicHoliday(
      date: DateTime(2026, 5, 1),
      nameAr: 'عيد العمال',
      nameEn: 'Labor Day',
    ),
    PublicHoliday(
      date: DateTime(2026, 5, 26),
      nameAr: 'وقفة عرفات',
      nameEn: 'Day of Arafah',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 5, 27),
      nameAr: 'عيد الأضحى (اليوم الأول)',
      nameEn: 'Eid al-Adha (Day 1)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 5, 28),
      nameAr: 'عيد الأضحى (اليوم الثاني)',
      nameEn: 'Eid al-Adha (Day 2)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 5, 29),
      nameAr: 'عيد الأضحى (اليوم الثالث)',
      nameEn: 'Eid al-Adha (Day 3)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 6, 16),
      nameAr: 'رأس السنة الهجرية',
      nameEn: 'Islamic New Year',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 6, 30),
      nameAr: 'ثورة 30 يونيو',
      nameEn: 'June 30 Revolution Day',
    ),
    PublicHoliday(
      date: DateTime(2026, 7, 23),
      nameAr: 'ثورة 23 يوليو',
      nameEn: 'July 23 Revolution Day',
    ),
    PublicHoliday(
      date: DateTime(2026, 8, 25),
      nameAr: 'المولد النبوي الشريف',
      nameEn: "Prophet's Birthday",
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2026, 10, 6),
      nameAr: 'عيد القوات المسلحة (6 أكتوبر)',
      nameEn: 'Armed Forces Day (Oct 6)',
    ),
    // --- 2027 ---
    PublicHoliday(
      date: DateTime(2027, 1, 7),
      nameAr: 'عيد الميلاد المجيد',
      nameEn: 'Coptic Christmas Day',
    ),
    PublicHoliday(
      date: DateTime(2027, 1, 25),
      nameAr: 'ثورة 25 يناير وعيد الشرطة',
      nameEn: 'Jan 25 Revolution & Police Day',
    ),
    PublicHoliday(
      date: DateTime(2027, 3, 9),
      nameAr: 'عيد الفطر (اليوم الأول)',
      nameEn: 'Eid al-Fitr (Day 1)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 3, 10),
      nameAr: 'عيد الفطر (اليوم الثاني)',
      nameEn: 'Eid al-Fitr (Day 2)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 3, 11),
      nameAr: 'عيد الفطر (اليوم الثالث)',
      nameEn: 'Eid al-Fitr (Day 3)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 4, 25),
      nameAr: 'عيد تحرير سيناء',
      nameEn: 'Sinai Liberation Day',
    ),
    PublicHoliday(
      date: DateTime(2027, 5, 1),
      nameAr: 'عيد العمال',
      nameEn: 'Labor Day',
    ),
    PublicHoliday(
      date: DateTime(2027, 5, 3),
      nameAr: 'شم النسيم',
      nameEn: 'Sham el-Nessim',
    ),
    PublicHoliday(
      date: DateTime(2027, 5, 16),
      nameAr: 'وقفة عرفات',
      nameEn: 'Day of Arafah',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 5, 17),
      nameAr: 'عيد الأضحى (اليوم الأول)',
      nameEn: 'Eid al-Adha (Day 1)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 5, 18),
      nameAr: 'عيد الأضحى (اليوم الثاني)',
      nameEn: 'Eid al-Adha (Day 2)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 5, 19),
      nameAr: 'عيد الأضحى (اليوم الثالث)',
      nameEn: 'Eid al-Adha (Day 3)',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 6, 6),
      nameAr: 'رأس السنة الهجرية',
      nameEn: 'Islamic New Year',
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 6, 30),
      nameAr: 'ثورة 30 يونيو',
      nameEn: 'June 30 Revolution Day',
    ),
    PublicHoliday(
      date: DateTime(2027, 7, 23),
      nameAr: 'ثورة 23 يوليو',
      nameEn: 'July 23 Revolution Day',
    ),
    PublicHoliday(
      date: DateTime(2027, 8, 15),
      nameAr: 'المولد النبوي الشريف',
      nameEn: "Prophet's Birthday",
      isIslamicLunar: true,
    ),
    PublicHoliday(
      date: DateTime(2027, 10, 6),
      nameAr: 'عيد القوات المسلحة (6 أكتوبر)',
      nameEn: 'Armed Forces Day (Oct 6)',
    ),
  ];

  static final Map<String, PublicHoliday> _byKey = {
    for (final h in all) h.dateKey: h,
  };

  static PublicHoliday? holidayForDate(DateTime date) =>
      _byKey[formatIsoDateKey(date)];

  static bool isHoliday(DateTime date) => holidayForDate(date) != null;

  static List<PublicHoliday> upcoming({DateTime? from, int limit = 5}) {
    final now = from ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return all
        .where((h) => !h.date.isBefore(today))
        .take(limit)
        .toList();
  }
}
