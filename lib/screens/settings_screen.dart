import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/app_controller.dart';
import '../theme/app_theme.dart';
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
