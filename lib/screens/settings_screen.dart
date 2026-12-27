import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shift_schedule_editor.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final s = AppStrings.of(context);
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

          // --- أيام وساعات العمل والورديات ---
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

          // --- حساسية السياج والتنبيه ---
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
                    s.isEn
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                  ),
                  onTap: controller.openSystemSettings,
                ),
              ],
            ),
          ),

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
