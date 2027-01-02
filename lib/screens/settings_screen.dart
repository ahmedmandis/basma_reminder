import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/app_controller.dart';
import '../services/egypt_holidays.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/shift_schedule_editor.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _showSetPinDialog(BuildContext context) async {
    final controller = context.read<AppController>();
    final isEn = AppStrings.of(context).isEn;
    final pinCtrl = TextEditingController(
      text: controller.settings.appLockPin ?? '',
    );

    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEn ? 'Set 4-Digit PIN' : 'تحديد رمز PIN (4 أرقام)'),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 4,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            hintText: '••••',
            labelText: isEn ? 'PIN Code' : 'الرمز السري',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isEn ? 'Cancel' : 'إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final v = pinCtrl.text.trim();
              if (v.length == 4) {
                Navigator.pop(ctx, v);
              }
            },
            child: Text(isEn ? 'Save' : 'حفظ'),
          ),
        ],
      ),
    );
    pinCtrl.dispose();

    if (saved != null) {
      await controller.updateSettings(
        controller.settings.copyWith(appLockPin: saved, appLockEnabled: true),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final settings = controller.settings;
    final perms = controller.permissions;
    final isAndroid = !kIsWeb && Platform.isAndroid;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.settingsTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: s.refreshPermissionsTooltip,
            onPressed: controller.refreshPermissions,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // --- اللغة ---
          _SectionTitle(s.languageSectionTitle),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'system', label: Text(s.langSystem)),
                  ButtonSegment(value: 'ar', label: Text(s.langArabic)),
                  ButtonSegment(value: 'en', label: Text(s.langEnglish)),
                ],
                selected: {settings.languageCode},
                onSelectionChanged: (sel) {
                  controller.updateSettings(
                    settings.copyWith(languageCode: sel.first),
                  );
                },
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- أيام وساعات العمل والورديات والتقويم ---
          _SectionTitle(s.globalScheduleTitle),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: ShiftScheduleEditor(
                schedule: settings.globalSchedule,
                showBuffers: true,
                onChanged: (nextSchedule) => controller.updateSettings(
                  settings.copyWith(globalSchedule: nextSchedule),
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- حساسية السياج والتنبيه + اختبار المنبه ---
          _SectionTitle(s.sensitivitySectionTitle),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.defaultRadiusLabel(settings.defaultRadiusMeters.round()),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Slider(
                    value: settings.defaultRadiusMeters,
                    min: 50,
                    max: 1000,
                    divisions: 19,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(defaultRadiusMeters: v),
                    ),
                  ),
                  Text(
                    s.hysteresisLabel(settings.hysteresisMeters.round()),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    s.hysteresisDescription,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Slider(
                    value: settings.hysteresisMeters,
                    min: 10,
                    max: 100,
                    divisions: 9,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(hysteresisMeters: v),
                    ),
                  ),
                  const Divider(height: 18),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.soundToggle),
                    value: settings.enableSound,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(enableSound: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.vibrationToggle),
                    value: settings.enableVibration,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(enableVibration: v),
                    ),
                  ),
                  const Divider(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        await controller.scheduleTestAlarm10s();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isEn
                                    ? 'Test alarm set! Lock your screen now — it will ring in 10 seconds.'
                                    : 'تم ضبط الاختبار! اقفل الشاشة الآن وسيرنّ المنبه بعد 10 ثوانٍ.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.alarm_add_rounded),
                      label: Text(
                        isEn
                            ? 'Test Alarm in 10 Seconds'
                            : 'اختبار المنبه بعد 10 ثواني',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- مميزات ذكية وتنبيهات متقدمة (v1.3.0) ---
          _SectionTitle(
            isEn
                ? 'Smart Alerts, Holidays & Battery'
                : 'التنبيهات الذكية والإجازات الرسمية',
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(
                      Icons.alarm_on_rounded,
                      color: AppColors.primary,
                    ),
                    title: Text(
                      isEn
                          ? 'Pre-Shift Punch Reminder'
                          : 'تذكير قبل موعد البصمة',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: Text(
                      isEn
                          ? 'Remind me ${settings.preShiftReminderMinutes} min before shift starts'
                          : 'فكّرني قبل بداية الوردية بـ ${settings.preShiftReminderMinutes} دقيقة',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    value: settings.preShiftReminderEnabled,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(preShiftReminderEnabled: v),
                    ),
                  ),
                  if (settings.preShiftReminderEnabled) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final m in [5, 10, 15, 20, 30])
                          ChoiceChip(
                            label: Text(
                              isEn ? '${m}m' : '$m د',
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: settings.preShiftReminderMinutes == m,
                            onSelected: (_) => controller.updateSettings(
                              settings.copyWith(preShiftReminderMinutes: m),
                            ),
                          ),
                      ],
                    ),
                    Slider(
                      value: settings.preShiftReminderMinutes
                          .toDouble()
                          .clamp(1, 60),
                      min: 1,
                      max: 60,
                      divisions: 59,
                      label: isEn
                          ? '${settings.preShiftReminderMinutes} min'
                          : '${settings.preShiftReminderMinutes} د',
                      onChanged: (v) => controller.updateSettings(
                        settings.copyWith(preShiftReminderMinutes: v.round()),
                      ),
                    ),
                  ],
                  const Divider(height: 20),
                  Text(
                    isEn
                        ? 'Alarm Tone / Silent Mode Override'
                        : 'نمط صوت المنبه / تجاوز الصامت',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'alarm',
                        label: Text(isEn ? 'Alarm' : 'منبه (تجاوز الصامت)'),
                      ),
                      ButtonSegment(
                        value: 'ringtone',
                        label: Text(isEn ? 'Ring' : 'رنين'),
                      ),
                      ButtonSegment(
                        value: 'notification',
                        label: Text(isEn ? 'Alert' : 'عادي'),
                      ),
                    ],
                    selected: {settings.alarmToneMode},
                    onSelectionChanged: (sel) => controller.updateSettings(
                      settings.copyWith(alarmToneMode: sel.first),
                    ),
                  ),
                  const Divider(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? '20-min Safety Check'
                          : 'تذكير أمان إضافي إذا نسيت البصمة',
                    ),
                    subtitle: Text(
                      isEn
                          ? 'Extra strong alert after ${settings.safetyCheckMinutes} min if still unconfirmed'
                          : 'يرسل تنبيهاً قوياً بعد ${settings.safetyCheckMinutes} دقيقة إذا لم تؤكد البصمة',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    value: settings.safetyCheckEnabled,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(safetyCheckEnabled: v),
                    ),
                  ),
                  if (settings.safetyCheckEnabled)
                    Slider(
                      value: settings.safetyCheckMinutes.toDouble().clamp(10, 45),
                      min: 10,
                      max: 45,
                      divisions: 7,
                      label: '${settings.safetyCheckMinutes}m',
                      onChanged: (v) => controller.updateSettings(
                        settings.copyWith(safetyCheckMinutes: v.round()),
                      ),
                    ),
                  const Divider(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Skip Egypt Official Holidays'
                          : 'إيقاف التنبيهات في الإجازات الرسمية (مصر)',
                    ),
                    subtitle: Text(
                      () {
                        final next = EgyptHolidays.upcoming(limit: 2);
                        if (next.isEmpty) {
                          return isEn ? '2026–2027 calendar' : 'تقويم 2026–2027';
                        }
                        return next
                            .map(
                              (h) =>
                                  '${h.name(isEn: isEn)} (${formatDate(h.date, isEn: isEn)})',
                            )
                            .join(' • ');
                      }(),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    value: settings.skipEgyptianHolidays,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(skipEgyptianHolidays: v),
                    ),
                  ),
                  const Divider(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Smart Battery Saver'
                          : 'وضع توفير البطارية الذكي',
                    ),
                    subtitle: Text(
                      isEn
                          ? 'Reduces GPS polling when far from work or outside shift hours'
                          : 'يخفف استهلاك الـ GPS عند البُعد عن العمل أو خارج وقت الوردية',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    value: settings.smartBatterySaver,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(smartBatterySaver: v),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- رصيد الإجازات (قابل للتعديل بالكامل بالكتابة) ---
          _SectionTitle(isEn ? 'Leave Balance' : 'رصيد الإجازات'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEn
                        ? 'Tap any number or total to type a custom value.'
                        : 'اضغط على الرقم أو الإجمالي لكتابة القيمة التي تريدها بنفسك.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _LeaveCounterRow(
                    label: isEn ? 'Annual Leave' : 'الإجازة السنوية',
                    used: settings.annualLeaveUsed,
                    total: settings.annualLeaveTotal,
                    isEn: isEn,
                    onChange: (v) => controller.updateSettings(
                      settings.copyWith(annualLeaveUsed: v.clamp(0, 365)),
                    ),
                    onTotalChange: (v) => controller.updateSettings(
                      settings.copyWith(annualLeaveTotal: v.clamp(0, 365)),
                    ),
                  ),
                  const Divider(height: 14),
                  _LeaveCounterRow(
                    label: isEn ? 'Casual Leave' : 'الإجازة العارضة',
                    used: settings.casualLeaveUsed,
                    total: settings.casualLeaveTotal,
                    isEn: isEn,
                    onChange: (v) => controller.updateSettings(
                      settings.copyWith(casualLeaveUsed: v.clamp(0, 365)),
                    ),
                    onTotalChange: (v) => controller.updateSettings(
                      settings.copyWith(casualLeaveTotal: v.clamp(0, 365)),
                    ),
                  ),
                  const Divider(height: 14),
                  _LeaveCounterRow(
                    label: isEn ? 'Sick Leave' : 'الإجازة المرضية',
                    used: settings.sickLeaveUsed,
                    total: settings.sickLeaveTotal,
                    isOptionalTotal: true,
                    isEn: isEn,
                    onChange: (v) => controller.updateSettings(
                      settings.copyWith(sickLeaveUsed: v.clamp(0, 365)),
                    ),
                    onTotalChange: (v) => controller.updateSettings(
                      settings.copyWith(sickLeaveTotal: v.clamp(0, 365)),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- التنبيهات الذكية (v1.4.0) ---
          _SectionTitle(isEn ? 'Smart Reminders' : 'التنبيهات الذكية'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.swap_horiz_rounded),
                  title: Text(
                    isEn
                        ? 'Shift Change Eve Alert'
                        : 'تنبيه قبل تغيير الوردية بيوم',
                  ),
                  subtitle: Text(
                    isEn
                        ? 'Notify the evening before at ${formatHourMinute12(settings.shiftChangeReminderHour, 0, isEn: true)}'
                        : 'إشعار مساء اليوم السابق الساعة ${formatHourMinute12(settings.shiftChangeReminderHour, 0, isEn: false)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.shiftChangeReminderEnabled,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(shiftChangeReminderEnabled: v),
                  ),
                ),
                if (settings.shiftChangeReminderEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final h in [18, 19, 20, 21, 22])
                          ChoiceChip(
                            label: Text(
                              formatHourMinute12(h, 0, isEn: isEn),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: settings.shiftChangeReminderHour == h,
                            onSelected: (_) => controller.updateSettings(
                              settings.copyWith(shiftChangeReminderHour: h),
                            ),
                          ),
                      ],
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.logout_rounded),
                  title: Text(
                    isEn
                        ? 'Forgot Punch-Out Alert'
                        : 'تنبيه نسيان بصمة الانصراف',
                  ),
                  subtitle: Text(
                    isEn
                        ? 'Remind ${settings.forgotCheckoutDelayMinutes}m after shift ends if no check-out logged'
                        : 'تذكير بعد نهاية الشفت بـ ${settings.forgotCheckoutDelayMinutes} دقيقة لو مبصمتش انصراف',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.forgotCheckoutReminderEnabled,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(forgotCheckoutReminderEnabled: v),
                  ),
                ),
                if (settings.forgotCheckoutReminderEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final m in [15, 30, 45, 60])
                          ChoiceChip(
                            label: Text(
                              isEn ? '${m}m' : '$m د',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: settings.forgotCheckoutDelayMinutes == m,
                            onSelected: (_) => controller.updateSettings(
                              settings.copyWith(forgotCheckoutDelayMinutes: m),
                            ),
                          ),
                      ],
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.directions_car_rounded),
                  title: Text(
                    isEn ? '"Time to Leave" Alert' : 'تذكير «امتى أتحرك؟»',
                  ),
                  subtitle: Text(
                    isEn
                        ? 'Notify ${settings.commuteMinutes}m before shift start based on commute time'
                        : 'تذكير قبل بداية الشفت بـ ${settings.commuteMinutes} دقيقة حسب مدة مشوارك',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.commuteReminderEnabled,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(commuteReminderEnabled: v),
                  ),
                ),
                if (settings.commuteReminderEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final m in [15, 20, 30, 45, 60, 90])
                          ChoiceChip(
                            label: Text(
                              isEn ? '${m}m' : '$m د',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: settings.commuteMinutes == m,
                            onSelected: (_) => controller.updateSettings(
                              settings.copyWith(commuteMinutes: m),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // --- الأوفر تايم والخصومات التقديرية (v1.4.0) ---
          _SectionTitle(
            isEn
                ? 'Overtime & Deduction Estimate'
                : 'الأوفر تايم والخصومات التقديرية',
          ),
          Card(
            child: _OvertimeSettingsCard(
              hourlyRate: settings.hourlyRate,
              overtimeMultiplier: settings.overtimeMultiplier,
              deductionMultiplier: settings.deductionMultiplier,
              currencySymbol: settings.currencySymbol,
              isEn: isEn,
              onSave: (rate, otMult, dedMult, currency) =>
                  controller.updateSettings(
                    settings.copyWith(
                      hourlyRate: rate,
                      overtimeMultiplier: otMult,
                      deductionMultiplier: dedMult,
                      currencySymbol: currency,
                    ),
                  ),
            ),
          ),

          const SizedBox(height: 18),

          // --- الأمان وقفل التطبيق ---
          _SectionTitle(isEn ? 'Security & App Lock' : 'الأمان وقفل التطبيق'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: Text(
                    isEn ? 'Enable App Lock' : 'قفل التطبيق بالبصمة / PIN',
                  ),
                  subtitle: Text(
                    isEn
                        ? 'Protect your attendance log when opening the app'
                        : 'حماية سجل حضورك عند فتح التطبيق',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.appLockEnabled,
                  onChanged: (v) {
                    if (v &&
                        (settings.appLockPin == null ||
                            settings.appLockPin!.isEmpty)) {
                      _showSetPinDialog(context);
                    } else {
                      controller.updateSettings(
                        settings.copyWith(appLockEnabled: v),
                      );
                    }
                  },
                ),
                if (settings.appLockEnabled) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: Text(
                      isEn ? 'Allow Fingerprint / Face' : 'السماح بالبصمة / الوجه',
                    ),
                    value: settings.useBiometrics,
                    onChanged: (v) => controller.updateSettings(
                      settings.copyWith(useBiometrics: v),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.pin_rounded),
                    title: Text(
                      isEn ? 'Change 4-Digit PIN' : 'تغيير رمز PIN (4 أرقام)',
                    ),
                    trailing: Icon(
                      isEn
                          ? Icons.chevron_right_rounded
                          : Icons.chevron_left_rounded,
                    ),
                    onTap: () => _showSetPinDialog(context),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),

          // --- النسخ الاحتياطي والاستعادة ---
          _SectionTitle(
            isEn ? 'Backup & Restore (JSON)' : 'النسخ الاحتياطي والاستعادة',
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isEn
                        ? 'Save all your work locations, shift calendars, and attendance logs into one JSON file or restore them on another phone.'
                        : 'احفظ جميع مواقعك وجداول الورديات والتقويم والسجل في ملف JSON واحد أو استرجعها على أي موبايل آخر.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isEn
                        ? 'Periodic Auto-Backup / Sync'
                        : 'المزامنة والنسخ الاحتياطي التلقائي الدوري',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'off',
                        label: Text(isEn ? 'Off' : 'إيقاف'),
                      ),
                      ButtonSegment(
                        value: 'daily',
                        label: Text(isEn ? 'Day' : 'يومي'),
                      ),
                      ButtonSegment(
                        value: 'weekly',
                        label: Text(isEn ? 'Week' : 'أسبوعي'),
                      ),
                      ButtonSegment(
                        value: 'monthly',
                        label: Text(isEn ? 'Month' : 'شهري'),
                      ),
                    ],
                    selected: {settings.autoBackupInterval},
                    onSelectionChanged: (sel) => controller.updateSettings(
                      settings.copyWith(autoBackupInterval: sel.first),
                    ),
                  ),
                  if (settings.lastAutoBackupAt != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      () {
                        final dt = DateTime.tryParse(settings.lastAutoBackupAt!);
                        if (dt == null) return '';
                        final text =
                            '${formatDate(dt, isEn: isEn)} • ${formatTime12(dt, isEn: isEn)}';
                        return isEn
                            ? 'Last auto-backup: $text'
                            : 'آخر نسخة تلقائية: $text';
                      }(),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final data = await controller.restoreLatestAutoBackup();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              data == null
                                  ? (isEn
                                        ? 'No auto-backup found yet'
                                        : 'لا توجد نسخة تلقائية محفوظة بعد')
                                  : (isEn
                                        ? 'Restored auto-backup (${data.locations.length} site(s), ${data.records.length} record(s)) ✓'
                                        : 'تمت استعادة آخر نسخة تلقائية (${data.locations.length} موقع، ${data.records.length} سجل) ✓'),
                            ),
                          ),
                        );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.history_toggle_off_rounded, size: 18),
                    label: Text(
                      isEn
                          ? 'Restore Latest Auto-Backup'
                          : 'استعادة آخر نسخة تلقائية',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: controller.isBusy
                              ? null
                              : () async {
                                  try {
                                    await controller.exportBackupJson();
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(content: Text('$e')),
                                      );
                                    }
                                  }
                                },
                          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                          label: Text(isEn ? 'Backup' : 'حفظ نسخة'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              final data = await controller.restoreBackupJson();
                              if (data != null && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isEn
                                          ? 'Restored ${data.locations.length} location(s) & ${data.records.length} record(s) ✓'
                                          : 'تمت الاستعادة بنجاح (${data.locations.length} موقع، ${data.records.length} سجل) ✓',
                                    ),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isEn
                                          ? 'Restore failed: $e'
                                          : 'تعذّرت الاستعادة: $e',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: Text(isEn ? 'Restore' : 'استعادة'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- الصلاحيات ---
          _SectionTitle(s.permissionsSectionTitle),
          Card(
            child: Column(
              children: [
                _PermissionTile(
                  s: s,
                  title: s.permLocWhenInUse,
                  granted: perms.locationWhenInUse,
                  onFix: controller.requestLocationWhenInUse,
                ),
                const Divider(height: 1),
                _PermissionTile(
                  s: s,
                  title: s.permLocAlways,
                  subtitle: s.permLocAlwaysSub,
                  granted: perms.locationAlways,
                  onFix: controller.requestLocationAlways,
                ),
                const Divider(height: 1),
                _PermissionTile(
                  s: s,
                  title: s.permNotifications,
                  granted: perms.notifications,
                  onFix: controller.requestNotificationsAndAlarms,
                ),
                if (isAndroid) ...[
                  const Divider(height: 1),
                  _PermissionTile(
                    s: s,
                    title: s.permExactAlarm,
                    subtitle: s.permExactAlarmSub,
                    granted: perms.exactAlarm,
                    onFix: controller.requestNotificationsAndAlarms,
                  ),
                  const Divider(height: 1),
                  _PermissionTile(
                    s: s,
                    title: s.permBatteryOpt,
                    subtitle: s.permBatteryOptSub,
                    granted: perms.batteryOptimizationIgnored,
                    onFix: controller.requestBatteryOptimizationExemption,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_rounded),
                  title: Text(s.openSystemSettings),
                  trailing: Icon(
                    isEn
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                  ),
                  onTap: controller.openSystemSettings,
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // --- تشخيص الإشعارات والسياج الجغرافي ---
          _SectionTitle(
            isEn
                ? 'Notification & Geofence Diagnostics'
                : 'سجل تشخيص الإشعارات والسياج',
          ),
          _DiagnosticsCard(controller: controller, isEn: isEn),

          const SizedBox(height: 18),

          // --- المظهر ---
          _SectionTitle(s.themeSectionTitle),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'system', label: Text(s.themeSystem)),
                  ButtonSegment(value: 'light', label: Text(s.themeLight)),
                  ButtonSegment(value: 'dark', label: Text(s.themeDark)),
                ],
                selected: {
                  settings.useSystemTheme
                      ? 'system'
                      : (settings.darkMode ? 'dark' : 'light'),
                },
                onSelectionChanged: (sel) {
                  final mode = sel.first;
                  controller.updateSettings(
                    settings.copyWith(
                      useSystemTheme: mode == 'system',
                      darkMode: mode == 'dark',
                    ),
                  );
                },
              ),
            ),
          ),

          const SizedBox(height: 18),

          // --- نصائح الدقة ---
          Card(
            color: AppColors.primary.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.lightbulb_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tipsTitle,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tipsBody,
                    style: const TextStyle(fontSize: 12.5, height: 1.55),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4, left: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final AppStrings s;
  final String title;
  final String? subtitle;
  final bool granted;
  final Future<Object?> Function() onFix;

  const _PermissionTile({
    required this.s,
    required this.title,
    this.subtitle,
    required this.granted,
    required this.onFix,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        granted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
        color: granted ? AppColors.success : AppColors.warning,
      ),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      subtitle: subtitle != null
          ? Text(subtitle!, style: const TextStyle(fontSize: 11.5))
          : null,
      trailing: granted
          ? Text(
              s.enabled,
              style: const TextStyle(
                color: AppColors.success,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            )
          : TextButton(onPressed: onFix, child: Text(s.enable)),
    );
  }
}

class _DiagnosticsCard extends StatelessWidget {
  final AppController controller;
  final bool isEn;

  const _DiagnosticsCard({required this.controller, required this.isEn});

  @override
  Widget build(BuildContext context) {
    final logs = controller.diagLogs;
    final syncError = controller.lastSyncMessage;
    final scheme = Theme.of(context).colorScheme;
    final settings = controller.settings;
    final isAndroid = !kIsWeb && Platform.isAndroid;
    final lastPos = controller.lastPositionAt;
    final regCount = controller.registeredGeofenceCount;

    String fmtTime(DateTime dt) =>
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isAndroid) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(
                  Icons.radar_rounded,
                  color: AppColors.primary,
                ),
                title: Text(
                  isEn
                      ? 'Active Background Monitoring (Recommended)'
                      : 'المراقبة النشطة الفورية بالخلفية (موصى به)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  isEn
                      ? 'Shows a quiet notification so Samsung/Android detects arrival instantly with the screen off.'
                      : 'يُبقي إشعاراً صامتاً بسيطاً ليمنع سامسونج وأندرويد من إيقاف الرصد والشاشة مغلقة.',
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: settings.highAccuracyBackgroundMode,
                onChanged: (v) => controller.updateSettings(
                  settings.copyWith(highAccuracyBackgroundMode: v),
                ),
              ),
              const Divider(height: 16),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (isAndroid)
                  Chip(
                    avatar: Icon(
                      controller.isBackgroundServiceRunning
                          ? Icons.check_circle_rounded
                          : Icons.pause_circle_outline_rounded,
                      size: 16,
                      color: controller.isBackgroundServiceRunning
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                    label: Text(
                      controller.isBackgroundServiceRunning
                          ? (isEn
                                ? 'Live monitor: ON'
                                : 'الخدمة النشطة: تعمل ✓')
                          : (isEn
                                ? 'Live monitor: OFF'
                                : 'الخدمة النشطة: متوقفة'),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                Chip(
                  avatar: const Icon(Icons.my_location_rounded, size: 16),
                  label: Text(
                    isEn
                        ? 'OS Geofences: ${regCount ?? '-'}'
                        : 'المسجّل بالنظام: ${regCount ?? '-'}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                if (lastPos != null)
                  Chip(
                    avatar: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(
                      isEn
                          ? 'Last GPS: ${fmtTime(lastPos)}'
                          : 'آخر تحديث GPS: ${fmtTime(lastPos)}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                if (controller.nativeStatus.lastDistance != null)
                  Chip(
                    avatar: const Icon(Icons.straighten_rounded, size: 16),
                    label: Text(
                      isEn
                          ? '${controller.nativeStatus.lastDistance!.round()}m (${controller.nativeStatus.lastProvider ?? ''})'
                          : 'المسافة: ${controller.nativeStatus.lastDistance!.round()}م (${controller.nativeStatus.lastProvider ?? ''})',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (syncError != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        syncError,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      final err = await controller.forceResyncGeofences();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            err == null
                                ? (isEn
                                      ? 'Geofences re-synced successfully ✓'
                                      : 'تمت إعادة تسجيل السياج الجغرافي بنجاح ✓')
                                : (isEn
                                      ? 'Sync error: $err'
                                      : 'حدث خطأ أثناء التسجيل: $err'),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      isEn ? 'Re-sync Geofences Now' : 'إعادة تسجيل السياج الآن',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: logs.isEmpty
                      ? null
                      : () async {
                          await controller.clearDiagLogs();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isEn ? 'Diagnostics log cleared' : 'تم مسح السجل',
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: Text(isEn ? 'Clear' : 'مسح السجل'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text(
                isEn
                    ? 'View Background Event Log (${logs.length})'
                    : 'عرض سجل أحداث الخلفية (${logs.length})',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                isEn
                    ? 'Shows the last 30 geofence triggers, skips & errors'
                    : 'يعرض آخر 30 حدث دخول/خروج أو سبب تخطي الإشعار',
                style: const TextStyle(fontSize: 11.5),
              ),
              children: [
                if (logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      isEn
                          ? 'No background events recorded yet.'
                          : 'لا توجد أحداث مسجّلة بعد. ستظهر هنا عند تسجيل السياج أو وصول/مغادرة موقع العمل.',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Container(
                    constraints: const BoxConstraints(maxHeight: 240),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: logs.length,
                      separatorBuilder: (_, _) => const Divider(height: 10),
                      itemBuilder: (_, i) => SelectableText(
                        logs[i],
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaveCounterRow extends StatelessWidget {
  final String label;
  final int used;
  final int? total;
  final bool isOptionalTotal;
  final bool isEn;
  final ValueChanged<int> onChange;
  final ValueChanged<int>? onTotalChange;

  const _LeaveCounterRow({
    required this.label,
    required this.used,
    required this.total,
    this.isOptionalTotal = false,
    required this.isEn,
    required this.onChange,
    this.onTotalChange,
  });

  Future<void> _promptNumber(
    BuildContext context, {
    required String title,
    required int initialValue,
    required ValueChanged<int> onSubmit,
    String? helper,
  }) async {
    final ctrl = TextEditingController(text: '$initialValue');
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: isEn ? 'Enter days' : 'أدخل عدد الأيام',
                helperText: helper,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isEn ? 'Cancel' : 'إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(ctrl.text.trim()) ?? initialValue;
              Navigator.pop(ctx, parsed.clamp(0, 365));
            },
            child: Text(isEn ? 'Save' : 'حفظ'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) onSubmit(result);
  }

  @override
  Widget build(BuildContext context) {
    final hasCap = total != null && total! > 0;
    final remaining = hasCap ? (total! - used).clamp(0, total!) : null;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onTotalChange == null
                    ? null
                    : () => _promptNumber(
                        context,
                        title: isEn
                            ? 'Set $label Total'
                            : 'تعديل إجمالي $label',
                        initialValue: total ?? 0,
                        helper: isOptionalTotal
                            ? (isEn
                                  ? 'Use 0 for no fixed limit'
                                  : 'ضع 0 إذا لم يوجد حد ثابت')
                            : null,
                        onSubmit: onTotalChange!,
                      ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          remaining != null
                              ? (isEn
                                    ? 'Left: $remaining / $total'
                                    : 'المتبقي: $remaining من $total يوم')
                              : (isEn
                                    ? 'Total: Unlimited (tap to set)'
                                    : 'الإجمالي: غير محدد (اضغط للتعديل)'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: remaining != null && remaining <= 3
                                ? AppColors.danger
                                : AppColors.primary,
                          ),
                        ),
                      ),
                      if (onTotalChange != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.edit_rounded,
                          size: 13,
                          color: remaining != null && remaining <= 3
                              ? AppColors.danger
                              : AppColors.primary,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          onPressed: used > 0 ? () => onChange(used - 1) : null,
          icon: const Icon(Icons.remove_rounded, size: 18),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _promptNumber(
            context,
            title: isEn ? 'Set $label Used' : 'تعديل المستخدم من $label',
            initialValue: used,
            onSubmit: onChange,
          ),
          child: Container(
            constraints: const BoxConstraints(minWidth: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            alignment: Alignment.center,
            child: Text(
              '$used',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.underline,
                decorationStyle: TextDecorationStyle.dotted,
              ),
            ),
          ),
        ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          onPressed: () => onChange(used + 1),
          icon: const Icon(Icons.add_rounded, size: 18),
        ),
      ],
    );
  }
}

class _OvertimeSettingsCard extends StatelessWidget {
  final double hourlyRate;
  final double overtimeMultiplier;
  final double deductionMultiplier;
  final String currencySymbol;
  final bool isEn;
  final void Function(
    double rate,
    double otMult,
    double dedMult,
    String currency,
  ) onSave;

  const _OvertimeSettingsCard({
    required this.hourlyRate,
    required this.overtimeMultiplier,
    required this.deductionMultiplier,
    required this.currencySymbol,
    required this.isEn,
    required this.onSave,
  });

  Future<void> _showEditDialog(BuildContext context) async {
    final rateCtrl = TextEditingController(
      text: hourlyRate > 0 ? hourlyRate.toStringAsFixed(1) : '',
    );
    final otCtrl = TextEditingController(text: overtimeMultiplier.toString());
    final dedCtrl = TextEditingController(text: deductionMultiplier.toString());
    final curCtrl = TextEditingController(text: currencySymbol);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isEn
              ? 'Overtime & Deduction Rules'
              : 'إعدادات الأوفر تايم والخصم',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: isEn ? 'Hourly Rate' : 'قيمة الساعة',
                  hintText: '50',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: otCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: isEn ? 'Overtime Multiplier' : 'معامل الإضافي',
                  helperText: isEn ? 'e.g. 1.5x' : 'مثلاً 1.5 = ساعة ونصف',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dedCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: isEn
                      ? 'Late Deduction Multiplier'
                      : 'معامل خصم التأخير',
                  helperText: isEn ? 'e.g. 1.0x' : 'مثلاً 1.0 = نفس قيمة الساعة',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: curCtrl,
                decoration: InputDecoration(
                  labelText: isEn ? 'Currency Symbol' : 'العملة',
                  hintText: isEn ? 'EGP' : 'ج.م',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isEn ? 'Cancel' : 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isEn ? 'Save' : 'حفظ'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final rate = double.tryParse(rateCtrl.text.trim()) ?? 0.0;
      final ot = double.tryParse(otCtrl.text.trim()) ?? 1.5;
      final ded = double.tryParse(dedCtrl.text.trim()) ?? 1.0;
      final cur = curCtrl.text.trim().isEmpty
          ? (isEn ? 'EGP' : 'ج.م')
          : curCtrl.text.trim();
      onSave(
        rate.clamp(0.0, 100000.0),
        ot.clamp(0.1, 10.0),
        ded.clamp(0.0, 10.0),
        cur,
      );
    }

    rateCtrl.dispose();
    otCtrl.dispose();
    dedCtrl.dispose();
    curCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final configured = hourlyRate > 0;
    return ListTile(
      leading: const Icon(Icons.calculate_rounded, color: AppColors.primary),
      title: Text(
        configured
            ? (isEn
                  ? 'Rate: ${hourlyRate.toStringAsFixed(1)} $currencySymbol / hr'
                  : 'سعر الساعة: ${hourlyRate.toStringAsFixed(1)} $currencySymbol')
            : (isEn
                  ? 'Set Hourly Rate (optional)'
                  : 'تحديد قيمة الساعة (اختياري)'),
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
      subtitle: Text(
        configured
            ? (isEn
                  ? 'Overtime: ${overtimeMultiplier}x • Deduction: ${deductionMultiplier}x'
                  : 'الإضافي: ${overtimeMultiplier}x • الخصم: ${deductionMultiplier}x')
            : (isEn
                  ? 'Shows estimated overtime pay & late deductions in History and PDF reports'
                  : 'يعرض الإضافي والخصومات التقديرية تلقائياً في السجل وتقرير PDF'),
        style: const TextStyle(fontSize: 11.5),
      ),
      trailing: const Icon(Icons.edit_rounded, size: 18),
      onTap: () => _showEditDialog(context),
    );
  }
}
