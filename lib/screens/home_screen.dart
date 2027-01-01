import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'ai_assistant_screen.dart';
import 'location_editor_screen.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tabIndex) onNavigateTab;

  const HomeScreen({super.key, required this.onNavigateTab});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _clockTimer;
  bool _refreshingGps = false;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshGps() async {
    final s = AppStrings.of(context);
    setState(() => _refreshingGps = true);
    final controller = context.read<AppController>();
    final pos = await controller.fetchCurrentPosition();
    if (!mounted) return;
    setState(() => _refreshingGps = false);
    if (pos == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.gpsError)));
    }
  }

  Future<void> _showShiftSwapDialog(
    BuildContext context,
    AppController controller,
  ) async {
    final isEn = AppStrings.of(context).isEn;
    final schedule = controller.settings.globalSchedule;
    final shifts = schedule.getShifts();
    DateTime pickedDate = DateTime.now();
    int selectedShift = 0;
    final colleagueCtrl = TextEditingController();

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEn ? 'Swap Shift with Colleague' : 'تبديل وردية مع زميل',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: pickedDate,
                    firstDate: DateTime.now().subtract(
                      const Duration(days: 30),
                    ),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (d != null) setModal(() => pickedDate = d);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                label: Text(formatDate(pickedDate, isEn: isEn)),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final sh in shifts)
                    ChoiceChip(
                      label: Text(
                        '${sh.shortName(isEn: isEn)} (${sh.timeRange(isEn: isEn)})',
                      ),
                      selected: selectedShift == sh.index,
                      onSelected: (_) =>
                          setModal(() => selectedShift = sh.index),
                    ),
                  ChoiceChip(
                    label: Text(isEn ? 'Day Off' : 'إجازة'),
                    selected: selectedShift == -1,
                    onSelected: (_) => setModal(() => selectedShift = -1),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: colleagueCtrl,
                decoration: InputDecoration(
                  labelText: isEn
                      ? 'Colleague Name (optional)'
                      : 'اسم الزميل (اختياري)',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.swap_horiz_rounded),
                label: Text(isEn ? 'Save Swap' : 'حفظ التبديل'),
              ),
            ],
          ),
        ),
        ),
      ),
      ),
    );

    if (confirmed == true) {
      await controller.swapShiftForDate(
        date: pickedDate,
        newShiftIndex: selectedShift,
        swappedWith: colleagueCtrl.text,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEn ? 'Shift swap saved to calendar ✓' : 'تم حفظ تبديل الوردية بالتقويم ✓',
            ),
          ),
        );
      }
    }
    colleagueCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final theme = Theme.of(context);
    final settings = controller.settings;
    final schedule = settings.globalSchedule;
    final pending = controller.pendingReminder;
    final locations = controller.locations;
    final today = controller.getTodaySummary();
    final now = DateTime.now();
    final inScheduleNow = schedule.isWithinSchedule(now);
    final currentShift = schedule.currentShiftAt(now);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.appName, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(
              s.appSubtitle,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: isEn ? 'Smart AI Assistant' : 'مساعد بصمتي الذكي',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AiAssistantScreen()),
            ),
            icon: const Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.primary,
            ),
          ),
          IconButton(
            tooltip: s.refreshGpsTooltip,
            onPressed: _refreshingGps ? null : _refreshGps,
            icon: _refreshingGps
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await controller.reloadFromDisk();
          await controller.fetchCurrentPosition();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (pending != null) ...[
              _PendingReminderCard(
                reminder: pending,
                s: s,
                onConfirm: () async {
                  await controller.confirmPendingReminder();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.punchConfirmedSnack)),
                    );
                  }
                },
                onSnooze: () =>
                    controller.snoozePendingReminder(const Duration(minutes: 5)),
                onDismiss: controller.dismissPendingReminder,
              ),
              const SizedBox(height: 14),
            ],
            _StatusHeroCard(
              s: s,
              isActive: settings.isMonitoringActive,
              inScheduleNow: inScheduleNow,
              enabledCount: controller.enabledLocations.length,
              scheduleSummary: schedule.toSummary(isEn: isEn),
              currentShiftText:
                  schedule.shiftSystem != ShiftSystem.fixed
                  ? (currentShift != null
                        ? '${s.shiftCurrentPrefix}: ${currentShift.shortName(isEn: isEn)} (${currentShift.timeRange(isEn: isEn)})'
                        : s.shiftNoActiveNow)
                  : null,
              onToggleActive: (value) => controller.updateSettings(
                settings.copyWith(isMonitoringActive: value),
              ),
            ),
            if (schedule.shiftSystem != ShiftSystem.fixed) ...[
              const SizedBox(height: 12),
              _QuickShiftSelectorCard(
                schedule: schedule,
                s: s,
                onChanged: (nextSchedule) => controller.updateSettings(
                  settings.copyWith(globalSchedule: nextSchedule),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _DayOffTodayCard(
              isDayOff: controller.isDayOffToday,
              isEn: isEn,
              onToggle: () async {
                await controller.toggleDayOffToday();
                if (context.mounted) {
                  final off = controller.isDayOffToday;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        off
                            ? (isEn
                                  ? "Today marked as Day Off — alerts paused"
                                  : 'تم تفعيل «إجازة اليوم» — لن تصلك تنبيهات اليوم')
                            : (isEn
                                  ? 'Day Off cancelled — alerts resumed'
                                  : 'تم إلغاء إجازة اليوم وعادت التنبيهات'),
                      ),
                    ),
                  );
                }
              },
            ),
            if (schedule.shiftSystem != ShiftSystem.fixed) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _showShiftSwapDialog(context, controller),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: Text(
                    isEn ? 'Swap a Shift with Colleague' : 'تبديل وردية مع زميل',
                  ),
                ),
              ),
            ],
            if (!controller.permissions.allCriticalGranted ||
                !controller.permissions.batteryOptimizationIgnored ||
                !controller.permissions.exactAlarm) ...[
              const SizedBox(height: 12),
              _PermissionBanner(
                s: s,
                permissions: controller.permissions,
                onOpenSettingsTab: () => widget.onNavigateTab(3),
              ),
            ],
            if (controller.lastSyncMessage != null) ...[
              const SizedBox(height: 10),
              Card(
                color: AppColors.danger.withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.danger),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.danger,
                  ),
                  title: Text(
                    isEn
                        ? 'Geofence registration issue'
                        : 'مشكلة في تسجيل السياج الجغرافي بالخلفية',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    controller.lastSyncMessage!,
                    style: const TextStyle(fontSize: 11.5),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: TextButton(
                    onPressed: controller.forceResyncGeofences,
                    child: Text(isEn ? 'Retry' : 'إعادة'),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              s.todaySummary,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _SummaryStatCard(
                    label: s.checkIn,
                    value: today.firstEnter != null
                        ? formatTime12(today.firstEnter!, isEn: isEn)
                        : '—',
                    icon: Icons.login_rounded,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryStatCard(
                    label: s.checkOut,
                    value: today.lastExit != null
                        ? formatTime12(today.lastExit!, isEn: isEn)
                        : '—',
                    icon: Icons.logout_rounded,
                    color: AppColors.danger,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryStatCard(
                    label: s.hours,
                    value: today.workedDuration != null
                        ? formatDuration(today.workedDuration!, isEn: isEn)
                        : '—',
                    icon: Icons.schedule_rounded,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.workLocationsCount(locations.length),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LocationEditorScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_location_alt_rounded, size: 18),
                  label: Text(s.addLocation),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (locations.isEmpty)
              _EmptyLocationsCard(
                s: s,
                onAdd: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LocationEditorScreen(),
                    ),
                  );
                },
              )
            else
              ...locations.map(
                (loc) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LocationLiveTile(
                    s: s,
                    location: loc,
                    distanceMeters: controller.distanceTo(loc),
                    onEdit: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LocationEditorScreen(existing: loc),
                        ),
                      );
                    },
                    onSimulateEnter: () => controller.simulateEvent(
                      location: loc,
                      eventType: AttendanceEventType.enter,
                    ),
                    onSimulateExit: () => controller.simulateEvent(
                      location: loc,
                      eventType: AttendanceEventType.exit,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickShiftSelectorCard extends StatelessWidget {
  final WorkSchedule schedule;
  final AppStrings s;
  final ValueChanged<WorkSchedule> onChanged;

  const _QuickShiftSelectorCard({
    required this.schedule,
    required this.s,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isEn = s.isEn;
    final shifts = schedule.getShifts();
    final allSelected = schedule.allShiftsSelected;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.swap_horiz_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  schedule.shiftSystem.label(isEn: isEn),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(s.shiftAllRotating),
                    selected: allSelected,
                    onSelected: (_) {
                      final allIds = List.generate(
                        schedule.shiftSystem.shiftCount,
                        (i) => i,
                      ).toSet();
                      onChanged(schedule.copyWith(activeShiftIndices: allIds));
                    },
                  ),
                  const SizedBox(width: 6),
                  ...shifts.map((shift) {
                    final isOnlyThis =
                        !allSelected &&
                        schedule.activeShiftIndices.length == 1 &&
                        schedule.activeShiftIndices.contains(shift.index);
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        avatar: Icon(
                          shift.crossesMidnight
                              ? Icons.nightlight_round
                              : Icons.wb_sunny_outlined,
                          size: 15,
                        ),
                        label: Text(
                          '${shift.shortName(isEn: isEn)} (${formatHourMinute12(shift.startHour, shift.startMinute, isEn: isEn)})',
                        ),
                        selected: isOnlyThis,
                        onSelected: (_) => onChanged(
                          schedule.copyWith(activeShiftIndices: {shift.index}),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingReminderCard extends StatelessWidget {
  final PendingReminder reminder;
  final AppStrings s;
  final VoidCallback onConfirm;
  final VoidCallback onSnooze;
  final VoidCallback onDismiss;

  const _PendingReminderCard({
    required this.reminder,
    required this.s,
    required this.onConfirm,
    required this.onSnooze,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isEn = s.isEn;
    final isEnter = reminder.eventType == AttendanceEventType.enter;
    final isAlarm = reminder.alertMode == AlertMode.repeatingAlarm;
    final isSnoozed =
        reminder.snoozedUntil != null &&
        reminder.snoozedUntil!.isAfter(DateTime.now());
    final accent = isEnter ? AppColors.warning : AppColors.danger;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                child: Icon(
                  isAlarm
                      ? Icons.notifications_active_rounded
                      : Icons.fingerprint_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.eventType.actionPrompt(isEn: isEn),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${reminder.locationName} • ${formatTime12(reminder.startedAt, isEn: isEn)}'
                      '${isSnoozed ? ' • ${s.snoozedUntil(formatTime12(reminder.snoozedUntil!, isEn: isEn))}' : ''}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isAlarm && !isSnoozed) ...[
            const SizedBox(height: 8),
            Text(
              s.alarmRepeatsEvery(reminder.repeatIntervalMinutes),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
              ),
              onPressed: onConfirm,
              icon: const Icon(Icons.check_circle_rounded),
              label: Text(s.confirmPunchBtn),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onSnooze,
                  icon: const Icon(Icons.snooze_rounded, size: 18),
                  label: Text(s.snooze5Btn),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextButton.icon(
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(s.dismiss),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusHeroCard extends StatelessWidget {
  final AppStrings s;
  final bool isActive;
  final bool inScheduleNow;
  final int enabledCount;
  final String scheduleSummary;
  final String? currentShiftText;
  final ValueChanged<bool> onToggleActive;

  const _StatusHeroCard({
    required this.s,
    required this.isActive,
    required this.inScheduleNow,
    required this.enabledCount,
    required this.scheduleSummary,
    this.currentShiftText,
    required this.onToggleActive,
  });

  @override
  Widget build(BuildContext context) {
    final gradientColors = isActive
        ? const [AppColors.primary, AppColors.primaryDark]
        : [Colors.blueGrey.shade600, Colors.blueGrey.shade800];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isActive
                      ? Icons.radar_rounded
                      : Icons.pause_circle_outline_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isActive ? s.monitoringActive : s.monitoringPaused,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      s.monitoringSubtitle(isActive, enabledCount),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: isActive,
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.success,
                onChanged: onToggleActive,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PillBadge(
                icon: inScheduleNow
                    ? Icons.work_history_rounded
                    : Icons.nightlight_round,
                text: inScheduleNow ? s.inScheduleNow : s.outOfScheduleNow,
                color: inScheduleNow
                    ? Colors.greenAccent.withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.16),
              ),
              _PillBadge(
                icon: Icons.calendar_today_rounded,
                text: scheduleSummary,
                color: Colors.white.withValues(alpha: 0.16),
              ),
              if (currentShiftText != null)
                _PillBadge(
                  icon: Icons.schedule_rounded,
                  text: currentShiftText!,
                  color: Colors.amberAccent.withValues(alpha: 0.22),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _PillBadge({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  final AppStrings s;
  final PermissionStatusSnapshot permissions;
  final VoidCallback onOpenSettingsTab;

  const _PermissionBanner({
    required this.s,
    required this.permissions,
    required this.onOpenSettingsTab,
  });

  @override
  Widget build(BuildContext context) {
    final missing = <String>[
      if (!permissions.locationAlways) s.permBgLocationShort,
      if (!permissions.notifications) s.permNotificationsShort,
      if (!permissions.exactAlarm)
        (s.isEn ? 'Exact Alarms' : 'المنبهات الدقيقة'),
      if (!permissions.batteryOptimizationIgnored)
        (s.isEn ? 'Unrestricted battery' : 'إيقاف توفير البطارية'),
    ];
    return Card(
      color: AppColors.warning.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.warning),
      ),
      child: ListTile(
        leading: const Icon(
          Icons.warning_amber_rounded,
          color: AppColors.warning,
        ),
        title: Text(
          s.completePermissionsTitle,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
        subtitle: Text(
          s.missingPermissions(missing.join(s.isEn ? ', ' : '، ')),
          style: const TextStyle(fontSize: 12),
        ),
        trailing: TextButton(
          onPressed: onOpenSettingsTab,
          child: Text(s.fix),
        ),
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryStatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLocationsCard extends StatelessWidget {
  final AppStrings s;
  final VoidCallback onAdd;

  const _EmptyLocationsCard({required this.s, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.location_on_rounded,
                size: 36,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              s.noLocationsYet,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              s.noLocationsSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_location_alt_rounded),
              label: Text(s.setWorkLocationNow),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationLiveTile extends StatelessWidget {
  final AppStrings s;
  final WorkLocation location;
  final double? distanceMeters;
  final VoidCallback onEdit;
  final VoidCallback onSimulateEnter;
  final VoidCallback onSimulateExit;

  const _LocationLiveTile({
    required this.s,
    required this.location,
    required this.distanceMeters,
    required this.onEdit,
    required this.onSimulateEnter,
    required this.onSimulateExit,
  });

  @override
  Widget build(BuildContext context) {
    final isEn = s.isEn;
    final inside = location.currentlyInside;
    final statusColor = !location.isEnabled
        ? Colors.grey
        : (inside ? AppColors.success : AppColors.primary);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: statusColor.withValues(alpha: 0.14),
                    foregroundColor: statusColor,
                    child: Icon(
                      inside ? Icons.business_rounded : Icons.place_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          location.name,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          location.isPolygon
                              ? (isEn
                                    ? 'Polygon (${location.polygonPoints.length} pts)'
                                    : 'مضلع (${location.polygonPoints.length} نقاط)') +
                                    (distanceMeters != null
                                        ? (isEn
                                              ? ' • Border: ${formatDistance(distanceMeters!, isEn: true)}'
                                              : ' • للحدود: ${formatDistance(distanceMeters!, isEn: false)}')
                                        : '')
                              : s.radiusAndDistance(
                                  location.radiusMeters.round(),
                                  distanceMeters != null
                                      ? formatDistance(
                                          distanceMeters!,
                                          isEn: isEn,
                                        )
                                      : null,
                                ),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      !location.isEnabled
                          ? s.paused
                          : (inside ? s.insideZone : s.outsideZone),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // زر واضح ومباشر لتعديل موقع العمل
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_location_alt_rounded, size: 18),
                  label: Text(s.editLocation),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onSimulateEnter,
                      icon: const Icon(Icons.login_rounded, size: 16),
                      label: Text(
                        s.simulateEnter,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onSimulateExit,
                      icon: const Icon(Icons.logout_rounded, size: 16),
                      label: Text(
                        s.simulateExit,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayOffTodayCard extends StatelessWidget {
  final bool isDayOff;
  final bool isEn;
  final VoidCallback onToggle;

  const _DayOffTodayCard({
    required this.isDayOff,
    required this.isEn,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDayOff ? Colors.blueGrey : AppColors.primary;
    return Card(
      color: isDayOff ? Colors.blueGrey.withValues(alpha: 0.12) : null,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          foregroundColor: color,
          child: Icon(
            isDayOff ? Icons.beach_access_rounded : Icons.event_available_rounded,
          ),
        ),
        title: Text(
          isDayOff
              ? (isEn ? 'Day Off Active Today' : 'اليوم محدّد كإجازة')
              : (isEn ? 'Taking Today Off?' : 'إجازة اليوم / إذن طارئ'),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        subtitle: Text(
          isDayOff
              ? (isEn
                    ? 'Punch reminders are paused for today only.'
                    : 'تنبيهات البصمة متوقفة لليوم فقط دون تعديل الجدول.')
              : (isEn
                    ? 'Pause reminders for today only'
                    : 'أوقف تنبيهات النهاردة فقط بدون تعديل الجدول'),
          style: const TextStyle(fontSize: 11.5),
        ),
        trailing: FilledButton.tonal(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onPressed: onToggle,
          child: Text(
            isDayOff
                ? (isEn ? 'Resume' : 'إلغاء')
                : (isEn ? 'Day Off' : 'تفعيل'),
          ),
        ),
      ),
    );
  }
}
