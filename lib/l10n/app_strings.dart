import 'package:material_ui/material_ui.dart';

/// ترجمة مركزية خفيفة للتطبيق بالكامل (العربية RTL / الإنجليزية LTR).
class AppStrings {
  final bool isEn;

  const AppStrings(this.isEn);

  factory AppStrings.of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return AppStrings(code == 'en');
  }

  factory AppStrings.fromCode(String languageCode, {Locale? systemLocale}) {
    if (languageCode == 'en') return const AppStrings(true);
    if (languageCode == 'ar') return const AppStrings(false);
    final sys = systemLocale?.languageCode ?? 'ar';
    return AppStrings(sys == 'en');
  }

  // --- عام ---
  String get appName => isEn ? 'Basmati' : 'بصمتي';
  String get appTitle =>
      isEn ? 'Basmati - Punch Reminder' : 'بصمتي - مُذكّر البصمة';
  String get appSubtitle => isEn
      ? 'Smart GPS attendance reminder'
      : 'مُذكّر البصمة الذكي بالموقع';
  String get navHome => isEn ? 'Home' : 'الرئيسية';
  String get navLocations => isEn ? 'Locations' : 'المواقع';
  String get navHistory => isEn ? 'History' : 'السجل';
  String get navSettings => isEn ? 'Settings' : 'الإعدادات';
  String get edit => isEn ? 'Edit' : 'تعديل';
  String get editLocation => isEn ? 'Edit Location' : 'تعديل الموقع';
  String get delete => isEn ? 'Delete' : 'حذف';
  String get cancel => isEn ? 'Cancel' : 'إلغاء';
  String get save => isEn ? 'Save' : 'حفظ';
  String get dismiss => isEn ? 'Dismiss' : 'تجاهل';
  String get fix => isEn ? 'Fix' : 'إصلاح';
  String get enable => isEn ? 'Enable' : 'تفعيل';
  String get enabled => isEn ? 'On' : 'مفعّل';
  String get paused => isEn ? 'Paused' : 'متوقف';
  String get yes => isEn ? 'Yes' : 'نعم';
  String get no => isEn ? 'No' : 'لا';
  String unexpectedError(String details) => isEn
      ? 'An unexpected error occurred:\n$details'
      : 'حدث خطأ غير متوقع:\n$details';

  // --- أنواع التنبيه والحالات ---
  String alertModeLabel(bool isAlarm) => isEn
      ? (isAlarm ? 'Repeating Alarm' : 'Normal Notification')
      : (isAlarm ? 'منبه متكرر' : 'إشعار عادي');

  String eventShortLabel(bool isEnter) =>
      isEn ? (isEnter ? 'Check-in' : 'Check-out') : (isEnter ? 'حضور' : 'انصراف');

  String eventActionPrompt(bool isEnter) => isEn
      ? (isEnter ? "Don't forget to punch in" : "Don't forget to punch out")
      : (isEnter ? 'لا تنسَ بصمة الحضور' : 'لا تنسَ بصمة الانصراف');

  String statusLabel(String statusName) => switch (statusName) {
    'confirmed' => isEn ? 'Confirmed' : 'تمت البصمة',
    'dismissed' => isEn ? 'Dismissed' : 'تم التجاهل',
    _ => isEn ? 'Pending' : 'بانتظار التأكيد',
  };

  // --- الورديات ---
  String get shiftSystemTitle => isEn ? 'Work Shift System' : 'نظام العمل والورديات';
  String get shiftFixed => isEn ? 'Fixed Hours' : 'دوام ثابت';
  String get shiftThree8h => isEn ? '3 Shifts (8h)' : '3 ورديات (8 س)';
  String get shiftTwo12h => isEn ? '2 Shifts (12h)' : 'ورديتان (12 س)';
  String get shiftAnchorStart =>
      isEn ? 'First shift starts at' : 'بداية الوردية الأولى';
  String get shiftSelectActive =>
      isEn ? 'Active shifts for reminders:' : 'الورديات الفعّالة للتنبيه:';
  String get shiftAllRotating => isEn ? 'All (Rotating)' : 'الكل (تلقائي)';
  String get shiftMorning => isEn ? 'Morning Shift' : 'الوردية الصباحية';
  String get shiftEvening => isEn ? 'Evening Shift' : 'الوردية المسائية';
  String get shiftDay => isEn ? 'Day Shift' : 'الوردية النهارية';
  String get shiftNight => isEn ? 'Night Shift' : 'الوردية الليلية';
  String get shiftCurrentPrefix => isEn ? 'Current shift' : 'الوردية الحالية';
  String get shiftNoActiveNow =>
      isEn ? 'No active shift right now' : 'خارج وقت الورديات الآن';

  String shiftShortName({required bool isTwoShift, required int index}) {
    if (isTwoShift) {
      return index == 0 ? (isEn ? 'Day' : 'نهارية') : (isEn ? 'Night' : 'ليلية');
    }
    return switch (index) {
      0 => isEn ? 'Morning' : 'صباحية',
      1 => isEn ? 'Evening' : 'مسائية',
      _ => isEn ? 'Night' : 'ليلية',
    };
  }

  String shiftFullName({required bool isTwoShift, required int index}) {
    if (isTwoShift) {
      return index == 0 ? shiftDay : shiftNight;
    }
    return switch (index) {
      0 => shiftMorning,
      1 => shiftEvening,
      _ => shiftNight,
    };
  }

  String shiftRotationHint(bool isTwoShift) => isEn
      ? (isTwoShift
            ? 'Two 12-hour shifts auto-calculate around the clock (Day & Night).'
            : 'Three 8-hour shifts auto-calculate around the clock (Morning, Evening & Night).')
      : (isTwoShift
            ? 'تُحسب الورديتان تلقائياً (12 ساعة لكل وردية: نهارية وليلية على مدار اليوم).'
            : 'تُحسب الورديات الثلاث تلقائياً (8 ساعات لكل وردية: صباحية ومسائية وليلية).');

  // --- الرئيسية ---
  String get refreshGpsTooltip =>
      isEn ? 'Refresh location now' : 'تحديث الموقع الآن';
  String get gpsError => isEn
      ? 'Could not get current location. Make sure GPS and permission are enabled.'
      : 'تعذّر تحديد الموقع الحالي. تأكد من تفعيل GPS والصلاحية.';
  String get punchConfirmedSnack => isEn
      ? 'Attendance confirmed and reminders stopped ✓'
      : 'تم تأكيد البصمة وإيقاف التنبيهات بنجاح ✓';
  String get confirmPunchBtn => isEn ? 'Punch Confirmed ✓' : 'تمت البصمة ✓';
  String get snooze5Btn => isEn ? 'Snooze 5m' : 'غفوة 5 د';
  String snoozedUntil(String time) =>
      isEn ? 'Snoozed until $time' : 'مؤجّل حتى $time';
  String alarmRepeatsEvery(int mins) => isEn
      ? 'Alarm repeats every $mins min until you tap "Punch Confirmed".'
      : 'المنبه يتكرر كل $mins دقيقة حتى تضغط «تمت البصمة».';
  String get monitoringActive =>
      isEn ? 'Auto-monitoring is active' : 'المراقبة التلقائية نشطة';
  String get monitoringPaused =>
      isEn ? 'Monitoring is paused' : 'المراقبة متوقفة';
  String monitoringSubtitle(bool active, int count) => isEn
      ? (active
            ? '$count active location(s) • running in background'
            : 'Turn on to receive punch reminders')
      : (active
            ? '$count موقع مفعّل • يعمل في الخلفية'
            : 'فعّل المفتاح لاستقبال تذكيرات البصمة');
  String get inScheduleNow => isEn ? 'In shift now' : 'ضمن وقت الدوام الآن';
  String get outOfScheduleNow => isEn ? 'Off-shift now' : 'خارج وقت الدوام';
  String get completePermissionsTitle => isEn
      ? 'Complete permissions for reliable background alerts'
      : 'أكمل الصلاحيات ليعمل في الخلفية بدقة';
  String missingPermissions(String list) =>
      isEn ? 'Missing: $list' : 'ناقص: $list';
  String get permBgLocationShort =>
      isEn ? 'Always-on background location' : 'الموقع دائماً في الخلفية';
  String get permNotificationsShort => isEn ? 'Notifications' : 'الإشعارات';
  String get todaySummary => isEn ? "Today's Summary" : 'ملخص اليوم';
  String get checkIn => isEn ? 'Check-in' : 'الحضور';
  String get checkOut => isEn ? 'Check-out' : 'الانصراف';
  String get hours => isEn ? 'Hours' : 'الساعات';
  String workLocationsCount(int count) =>
      isEn ? 'Work Locations ($count)' : 'مواقع العمل ($count)';
  String get addLocation => isEn ? 'Add Location' : 'إضافة موقع';
  String get noLocationsYet =>
      isEn ? 'No work location added yet' : 'لم تُضف موقع العمل بعد';
  String get noLocationsSubtitle => isEn
      ? 'Pick your workplace on the map or use your current GPS location, then choose a reminder radius (e.g. 150 m).'
      : 'حدّد مكان شغلك على الخريطة أو باستخدام موقعك الحالي، واختر نطاق التنبيه (مثلاً 150 متر).';
  String get setWorkLocationNow =>
      isEn ? 'Set Work Location Now' : 'تحديد موقع العمل الآن';
  String radiusAndDistance(int radius, String? distance) => isEn
      ? 'Radius: $radius m${distance != null ? ' • Distance: $distance' : ''}'
      : 'النطاق: $radius م${distance != null ? ' • البُعد الآن: $distance' : ''}';
  String get insideZone => isEn ? 'Inside' : 'داخل النطاق';
  String get outsideZone => isEn ? 'Outside' : 'خارج النطاق';
  String get simulateEnter => isEn ? 'Test Arrival' : 'محاكاة وصول';
  String get simulateExit => isEn ? 'Test Exit' : 'محاكاة مغادرة';

  // --- المواقع ---
  String get locationsTitle => isEn ? 'Work Locations' : 'مواقع العمل';
  String get noLocationsListTitle =>
      isEn ? 'No work locations added' : 'لا توجد مواقع عمل مضافة';
  String get noLocationsListSubtitle => isEn
      ? 'Add HQ and branches with a custom radius, alert style, and shift schedule for each site.'
      : 'يمكنك إضافة المقر الرئيسي والفروع، وتخصيص نصف القطر ونوع التنبيه لكل موقع.';
  String get deleteLocationTitle =>
      isEn ? 'Delete location?' : 'حذف الموقع؟';
  String deleteLocationBody(String name) => isEn
      ? 'Are you sure you want to permanently delete "$name"?'
      : 'هل تريد حذف «$name» نهائياً؟';
  String radiusChip(int radius) => isEn ? 'Radius $radius m' : 'نطاق $radius م';
  String distanceChip(String dist) => isEn ? '$dist away' : 'يبعد $dist';
  String get enterPrefix => isEn ? 'Arrival' : 'وصول';
  String get exitPrefix => isEn ? 'Exit' : 'مغادرة';
  String get customScheduleBadge => isEn ? 'Custom schedule' : 'دوام مخصّص';
  String get globalScheduleBadge =>
      isEn ? 'Global schedule' : 'حسب الدوام العام';

  // --- محرر الموقع ---
  String get addLocationTitle => isEn ? 'Add Work Location' : 'إضافة موقع عمل';
  String get editLocationTitle => isEn ? 'Edit Work Location' : 'تعديل موقع العمل';
  String get locationNameLabel => isEn ? 'Location Name' : 'اسم الموقع';
  String get locationNameHint =>
      isEn ? 'e.g. Main Office or Nasr City Branch' : 'مثال: المقر الرئيسي أو فرع المعادي';
  String get locationNameRequired =>
      isEn ? 'Please enter a name for the work location' : 'اكتب اسماً لموقع العمل';
  String get tapMapHint =>
      isEn ? 'Tap map to place pin' : 'اضغط على الخريطة لتحديد الموقع';
  String get currentGpsBtn =>
      isEn ? 'Use Current Location (GPS)' : 'استخدام موقعي الحالي (GPS)';
  String get coordsLabel => isEn ? 'Coordinates' : 'الإحداثيات';
  String get showManualCoords => isEn ? 'Manual input' : 'إدخال يدوي';
  String get hideManualCoords =>
      isEn ? 'Hide manual input' : 'إخفاء الإدخال اليدوي';
  String get latLabel => isEn ? 'Latitude' : 'خط العرض (Lat)';
  String get lngLabel => isEn ? 'Longitude' : 'خط الطول (Lng)';
  String get invalidCoords => isEn
      ? 'Please enter valid geographic coordinates.'
      : 'أدخل إحداثيات جغرافية صحيحة.';
  String get radiusSectionTitle =>
      isEn ? 'Reminder Radius' : 'نطاق التنبيه (نصف القطر)';
  String metersUnit(int m) => isEn ? '$m m' : '$m متر';
  String metersShort(int m) => isEn ? '$m m' : '$m م';
  String get alertStyleTitle => isEn ? 'Alert Style' : 'طريقة التنبيه';
  String get remindOnEnter =>
      isEn ? 'Remind on arrival (Check-in)' : 'تذكير عند الوصول (الحضور)';
  String get remindOnExit =>
      isEn ? 'Remind on departure (Check-out)' : 'تذكير عند المغادرة (الانصراف)';
  String get repeatEveryLabel => isEn ? 'Repeat alarm every:' : 'تكرار المنبه كل:';
  String minutesShort(int m) => isEn ? '${m}m' : '$m د';
  String get maxRepeatsLabel =>
      isEn ? 'Max repeat count' : 'الحد الأقصى لعدد التكرارات';
  String repeatsCount(int n) => isEn ? '$n times' : '$n مرات';
  String get followScheduleTitle =>
      isEn ? 'Follow work days & shift schedule' : 'الالتزام بأيام وساعات العمل';
  String get followScheduleSubtitle => isEn
      ? 'Prevents alerts on days off and outside working shifts'
      : 'يمنع التنبيهات في الإجازات وخارج أوقات الدوام';
  String get customBranchSchedule =>
      isEn ? 'Custom schedule for this location' : 'جدول دوام خاص بهذا الموقع';
  String get usingGlobalSchedule => isEn
      ? 'Using the global schedule from Settings'
      : 'يستخدم جدول الدوام العام من الإعدادات';
  String get saveChanges => isEn ? 'Save Changes' : 'حفظ التعديلات';
  String get saveAndEnable =>
      isEn ? 'Save & Enable Geofence' : 'حفظ الموقع وتفعيل السياج';
  String locationSavedSnack(String name, int radius) => isEn
      ? 'Saved "$name" with a $radius m radius ✓'
      : 'تم حفظ «$name» بنطاق $radius متر ✓';
  String startTimeBtn(String t) => isEn ? 'Start: $t' : 'بداية: $t';
  String endTimeBtn(String t) => isEn ? 'End: $t' : 'نهاية: $t';

  // --- السجل ---
  String get historyTitle => isEn ? 'Attendance Log' : 'سجل البصمات';
  String get exportCsvTooltip => isEn ? 'Export CSV' : 'تصدير CSV';
  String exportFailed(String err) =>
      isEn ? 'Could not export file: $err' : 'تعذّر تصدير الملف: $err';
  String get manualPunchFab => isEn ? 'Manual Punch' : 'بصمة يدوية';
  String get manualPunchTitle =>
      isEn ? 'Add Manual Punch' : 'تسجيل بصمة يدوية';
  String get checkInPunch => isEn ? 'Check-in' : 'بصمة حضور';
  String get checkOutPunch => isEn ? 'Check-out' : 'بصمة انصراف';
  String get locationDropdownLabel => isEn ? 'Location' : 'الموقع';
  String get noteOptionalLabel =>
      isEn ? 'Note (optional)' : 'ملاحظة (اختياري)';
  String get noteHint =>
      isEn ? 'e.g. Punched at back entrance' : 'مثال: بصمت من الباب الخلفي';
  String get savePunchBtn => isEn ? 'Save Punch' : 'حفظ البصمة';
  String get workDaysStat => isEn ? 'Work Days' : 'أيام الحضور';
  String get confirmedStat => isEn ? 'Confirmed' : 'مؤكدة';
  String get pendingStat => isEn ? 'Pending' : 'معلّقة';
  String get showSimulatedChip =>
      isEn ? 'Show simulated tests' : 'إظهار تجارب المحاكاة';
  String get simulatedBadge => isEn ? 'Simulated' : 'محاكاة';
  String get exportExcelCsv => isEn ? 'Export Excel/CSV' : 'تصدير Excel/CSV';
  String get noRecordsMonthTitle =>
      isEn ? 'No records this month' : 'لا توجد سجلات في هذا الشهر';
  String get noRecordsMonthSubtitle => isEn
      ? 'All arrival and departure times will be logged automatically here.'
      : 'ستُحفظ هنا كل أوقات الوصول والمغادرة تلقائياً.';
  String confirmedAtLabel(String time) =>
      isEn ? 'Confirmed at $time' : 'تمت البصمة الساعة $time';
  String get confirmPunchTooltip => isEn ? 'Confirm punch' : 'تأكيد البصمة';

  // --- الإعدادات ---
  String get settingsTitle => isEn ? 'Settings' : 'الإعدادات';
  String get refreshPermissionsTooltip =>
      isEn ? 'Refresh permission status' : 'تحديث حالة الصلاحيات';
  String get languageSectionTitle => isEn ? 'Language' : 'اللغة / Language';
  String get langSystem => isEn ? 'System' : 'تلقائي';
  String get langArabic => 'العربية';
  String get langEnglish => 'English';
  String get globalScheduleTitle =>
      isEn ? 'Global Work Days & Shifts' : 'أيام وساعات العمل والورديات';
  String get activeDaysLabel =>
      isEn ? 'Active days for reminders:' : 'الأيام الفعّالة للتنبيه:';
  String get overnightAutoNotice => isEn
      ? 'Overnight shift mode is active (crosses midnight).'
      : 'تم تفعيل وضع الشفت الليلي تلقائياً (يمتد لبعد منتصف الليل).';
  String bufferBeforeLabel(int m) =>
      isEn ? 'Before shift buffer: $m min' : 'هامش قبل الدوام: $m دقيقة';
  String bufferAfterLabel(int m) => isEn
      ? 'After shift buffer (overtime): $m min'
      : 'هامش بعد الدوام (للإضافي): $m دقيقة';
  String get sensitivitySectionTitle =>
      isEn ? 'Range & Alert Settings' : 'إعدادات النطاق والتنبيه';
  String defaultRadiusLabel(int m) =>
      isEn ? 'Default radius: $m m' : 'نصف القطر الافتراضي: $m متر';
  String hysteresisLabel(int m) => isEn
      ? 'Exit hysteresis margin: $m m'
      : 'هامش منع التذبذب عند الخروج: $m متر';
  String get hysteresisDescription => isEn
      ? 'Prevents repeated enter/exit alerts if GPS drifts near the 150 m edge.'
      : 'يمنع تكرار تنبيه الخروج والدخول إذا تحركت إشارة GPS قرب حافة الـ 150 متر.';
  String get soundToggle => isEn ? 'Alert sound' : 'صوت التنبيه';
  String get vibrationToggle => isEn ? 'Vibration' : 'الاهتزاز';
  String get permissionsSectionTitle =>
      isEn ? 'Permissions & Background Reliability' : 'الصلاحيات والعمل في الخلفية';
  String get permLocWhenInUse =>
      isEn ? 'Location while using the app' : 'الموقع أثناء استخدام التطبيق';
  String get permLocAlways =>
      isEn ? 'Location Always (background)' : 'الموقع دائماً (في الخلفية)';
  String get permLocAlwaysSub => isEn
      ? 'Required for alerts when the screen is off'
      : 'أساسي للتنبيه والشاشة مغلقة';
  String get permNotifications => isEn ? 'Notifications' : 'الإشعارات';
  String get permExactAlarm =>
      isEn ? 'Exact Alarms' : 'المنبهات الدقيقة (Exact Alarm)';
  String get permExactAlarmSub => isEn
      ? 'For accurate repeating alarms every few minutes'
      : 'لتكرار المنبه كل دقيقتين بدقة';
  String get permBatteryOpt =>
      isEn ? 'Ignore battery optimization' : 'استثناء من توفير البطارية';
  String get permBatteryOptSub => isEn
      ? 'Important on Xiaomi, Samsung, Oppo, and Huawei'
      : 'مهم على أجهزة شاومي وسامسونج وأوبو';
  String get openSystemSettings =>
      isEn ? 'Open app system settings' : 'فتح إعدادات النظام للتطبيق';
  String get themeSectionTitle => isEn ? 'Appearance' : 'المظهر';
  String get themeSystem => isEn ? 'System' : 'تلقائي';
  String get themeLight => isEn ? 'Light' : 'فاتح';
  String get themeDark => isEn ? 'Dark' : 'داكن';
  String get tipsTitle => isEn
      ? 'Tips for best Android & iPhone accuracy'
      : 'نصائح لأفضل دقة على أندرويد وآيفون';
  String get tipsBody => isEn
      ? '• Enable Precise Location and choose "Allow all the time".\n'
            '• Keep Wi-Fi on (even disconnected) for better indoor geofence accuracy.\n'
            '• On Samsung (One UI): set Battery to "Unrestricted" and add Basmati to "Never sleeping apps".\n'
            '• On Xiaomi / Oppo / Huawei: allow background activity & auto-start.\n'
            '• Supports Android 7.0 through Android 17 (API 24–37).'
      : '• فعّل الموقع الدقيق (Precise Location) واختر «السماح دائماً».\n'
            '• اترك Wi-Fi مفتوحاً حتى لو مش متصل، لأنه يحسّن دقة السياج الجغرافي داخل المباني.\n'
            '• على هواتف سامسونج (One UI): اضبط البطارية على «غير مقيّدة / Unrestricted» وأضف بصمتي إلى «التطبيقات التي لا توضع في وضع السكون أبداً / Never sleeping apps».\n'
            '• على شاومي / أوبو / هواوي: اسمح بالعمل في الخلفية وبالتشغيل التلقائي.\n'
            '• يدعم التطبيق إصدارات أندرويد من Android 7.0 حتى أحدث إصدار Android 17.';
}
