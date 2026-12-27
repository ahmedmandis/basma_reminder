import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'shift_calendar_widget.dart';

/// أداة مشتركة لضبط نظام العمل والورديات (دوام ثابت / 3 ورديات × 8 س / ورديتان × 12 س) + التقويم.
class ShiftScheduleEditor extends StatelessWidget {
  final WorkSchedule schedule;
  final ValueChanged<WorkSchedule> onChanged;
  final bool showBuffers;
  final bool compact;

  const ShiftScheduleEditor({
    super.key,
    required this.schedule,
    required this.onChanged,
    this.showBuffers = true,
    this.compact = false,
  });

  Future<void> _pickFixedTime(
    BuildContext context, {
    required bool isStart,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: isStart ? schedule.startHour : schedule.endHour,
        minute: isStart ? schedule.startMinute : schedule.endMinute,
      ),
    );
    if (picked == null) return;
    onChanged(
      isStart
          ? schedule.copyWith(
              startHour: picked.hour,
              startMinute: picked.minute,
            )
          : schedule.copyWith(endHour: picked.hour, endMinute: picked.minute),
    );
  }

  Future<void> _pickAnchorTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: schedule.firstShiftStartHour,
        minute: schedule.firstShiftStartMinute,
      ),
    );
    if (picked == null) return;
    onChanged(
      schedule.copyWith(
        firstShiftStartHour: picked.hour,
        firstShiftStartMinute: picked.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final shifts = schedule.getShifts();
    final isTwoShift = schedule.shiftSystem == ShiftSystem.twoShifts12h;
    final allSelected = schedule.allShiftsSelected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.shiftSystemTitle,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<ShiftSystem>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ShiftSystem.fixed,
                label: Text(
                  s.shiftFixed,
                  style: const TextStyle(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: ShiftSystem.threeShifts8h,
                label: Text(
                  s.shiftThree8h,
                  style: const TextStyle(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: ShiftSystem.twoShifts12h,
                label: Text(
                  s.shiftTwo12h,
                  style: const TextStyle(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {schedule.shiftSystem},
            onSelectionChanged: (selected) {
              final nextSystem = selected.first;
              final defaultActive = switch (nextSystem) {
                ShiftSystem.twoShifts12h => const {0, 1},
                ShiftSystem.threeShifts8h => const {0, 1, 2},
                ShiftSystem.fixed => const {0},
              };
              onChanged(
                schedule.copyWith(
                  shiftSystem: nextSystem,
                  activeShiftIndices: defaultActive,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),

        if (schedule.shiftSystem == ShiftSystem.fixed) ...[
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickFixedTime(context, isStart: true),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: Text(
                    s.startTimeBtn(
                      formatHourMinute12(
                        schedule.startHour,
                        schedule.startMinute,
                        isEn: isEn,
                      ),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickFixedTime(context, isStart: false),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: Text(
                    s.endTimeBtn(
                      formatHourMinute12(
                        schedule.endHour,
                        schedule.endMinute,
                        isEn: isEn,
                      ),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          if (schedule.isOvernight)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                s.overnightAutoNotice,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ] else ...[
          Text(
            s.shiftRotationHint(isTwoShift),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _pickAnchorTime(context),
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: Text(
              '${s.shiftAnchorStart}: '
              '${formatHourMinute12(schedule.firstShiftStartHour, schedule.firstShiftStartMinute, isEn: isEn)}',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            s.shiftSelectActive,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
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
              ...shifts.map((shift) {
                final isSelected =
                    allSelected ||
                    schedule.activeShiftIndices.contains(shift.index);
                return FilterChip(
                  avatar: Icon(
                    shift.crossesMidnight
                        ? Icons.nightlight_round
                        : Icons.wb_sunny_outlined,
                    size: 16,
                  ),
                  label: Text(shift.shortName(isEn: isEn)),
                  selected: isSelected,
                  onSelected: (checked) {
                    final allIds = List.generate(
                      schedule.shiftSystem.shiftCount,
                      (i) => i,
                    ).toSet();
                    final current = allSelected
                        ? <int>{}
                        : {...schedule.activeShiftIndices}
                            .where((i) => allIds.contains(i))
                            .toSet();
                    if (allSelected) {
                      // إذا ضغط على وردية بينما الكل محدد، نختار هذه الوردية فقط.
                      current.add(shift.index);
                    } else if (checked) {
                      current.add(shift.index);
                    } else {
                      current.remove(shift.index);
                    }
                    onChanged(
                      schedule.copyWith(
                        activeShiftIndices: current.isEmpty ? allIds : current,
                      ),
                    );
                  },
                );
              }),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: shifts.map((shift) {
                final enabled =
                    allSelected ||
                    schedule.activeShiftIndices.contains(shift.index);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        shift.crossesMidnight
                            ? Icons.nightlight_round
                            : (shift.index == 0
                                  ? Icons.wb_sunny_rounded
                                  : Icons.wb_twilight_rounded),
                        size: 18,
                        color: enabled ? AppColors.primary : Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.shiftFullName(
                            isTwoShift: isTwoShift,
                            index: shift.index,
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: enabled ? null : Colors.grey,
                          ),
                        ),
                      ),
                      Text(
                        shift.timeRange(isEn: isEn),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: enabled ? AppColors.primary : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],

        const SizedBox(height: 12),
        Text(
          s.activeDaysLabel,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: appWeekdays.map((d) {
            final selected = schedule.workingDays.contains(d.weekday);
            return FilterChip(
              label: Text(
                compact
                    ? (isEn ? d.enShort : d.arShort)
                    : (isEn ? d.en : d.ar),
              ),
              selected: selected,
              onSelected: (checked) {
                final nextDays = {...schedule.workingDays};
                if (checked) {
                  nextDays.add(d.weekday);
                } else {
                  nextDays.remove(d.weekday);
                }
                onChanged(schedule.copyWith(workingDays: nextDays));
              },
            );
          }).toList(),
        ),

        const SizedBox(height: 16),
        ShiftCalendarWidget(schedule: schedule, onChanged: onChanged),

        if (showBuffers) ...[
          const Divider(height: 24),
          Text(
            s.bufferBeforeLabel(schedule.bufferMinutesBefore),
            style: const TextStyle(fontSize: 13),
          ),
          Slider(
            value: schedule.bufferMinutesBefore.toDouble(),
            min: 0,
            max: 180,
            divisions: 12,
            label: s.minutesShort(schedule.bufferMinutesBefore),
            onChanged: (v) =>
                onChanged(schedule.copyWith(bufferMinutesBefore: v.round())),
          ),
          Text(
            s.bufferAfterLabel(schedule.bufferMinutesAfter),
            style: const TextStyle(fontSize: 13),
          ),
          Slider(
            value: schedule.bufferMinutesAfter.toDouble(),
            min: 0,
            max: 240,
            divisions: 16,
            label: s.minutesShort(schedule.bufferMinutesAfter),
            onChanged: (v) =>
                onChanged(schedule.copyWith(bufferMinutesAfter: v.round())),
          ),
          const Divider(height: 18),
          Text(
            isEn
                ? 'Late grace period: ${schedule.graceMinutes} min'
                : 'فترة السماح قبل احتساب التأخير: ${schedule.graceMinutes} دقيقة',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          Slider(
            value: schedule.graceMinutes.toDouble(),
            min: 0,
            max: 60,
            divisions: 12,
            label: s.minutesShort(schedule.graceMinutes),
            onChanged: (v) =>
                onChanged(schedule.copyWith(graceMinutes: v.round())),
          ),
        ],
      ],
    );
  }
}
