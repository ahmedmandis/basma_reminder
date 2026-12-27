import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// تقويم تفاعلي لتحديد مدى أيام الورديات (مثلاً من 1 إلى 7 صباحية، من 8 إلى 14 ليلية، أو إجازة).
class ShiftCalendarWidget extends StatefulWidget {
  final WorkSchedule schedule;
  final ValueChanged<WorkSchedule> onChanged;

  const ShiftCalendarWidget({
    super.key,
    required this.schedule,
    required this.onChanged,
  });

  @override
  State<ShiftCalendarWidget> createState() => _ShiftCalendarWidgetState();
}

class _ShiftCalendarWidgetState extends State<ShiftCalendarWidget> {
  late DateTime _displayedMonth;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  int _selectedShiftIndex = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _displayedMonth = DateTime(now.year, now.month);
    _selectedShiftIndex = 0;
  }

  void _shiftMonth(int delta) {
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + delta,
      );
    });
  }

  void _onTapDay(DateTime day) {
    final normalized = DateTime(day.year, day.month, day.day);
    setState(() {
      if (_rangeStart == null || (_rangeStart != null && _rangeEnd != null)) {
        _rangeStart = normalized;
        _rangeEnd = null;
      } else {
        if (normalized.isBefore(_rangeStart!)) {
          _rangeEnd = _rangeStart;
          _rangeStart = normalized;
        } else {
          _rangeEnd = normalized;
        }
      }
    });
  }

  void _saveRange() {
    final start = _rangeStart;
    if (start == null) return;
    final end = _rangeEnd ?? start;

    final maxShift = widget.schedule.shiftSystem.shiftCount - 1;
    final safeShiftIndex = _selectedShiftIndex < 0
        ? -1
        : _selectedShiftIndex.clamp(0, maxShift);

    final assignment = ShiftAssignment(
      id: const Uuid().v4(),
      startDate: start,
      endDate: end,
      shiftIndex: safeShiftIndex,
    );

    final next = [...widget.schedule.calendarAssignments, assignment];
    widget.onChanged(widget.schedule.copyWith(calendarAssignments: next));
    setState(() {
      _rangeStart = null;
      _rangeEnd = null;
    });
  }

  void _deleteAssignment(String id) {
    final next = widget.schedule.calendarAssignments
        .where((a) => a.id != id)
        .toList();
    widget.onChanged(widget.schedule.copyWith(calendarAssignments: next));
  }

  Color _colorForShiftIndex(int idx) {
    if (idx < 0) return Colors.blueGrey;
    return switch (idx) {
      0 => AppColors.success,
      1 => AppColors.warning,
      _ => const Color(0xFF5C6BC0),
    };
  }

  String _labelForShiftIndex(int idx, AppStrings s) {
    if (idx < 0) return s.isEn ? 'Day Off' : 'إجازة';
    if (widget.schedule.shiftSystem == ShiftSystem.fixed) {
      return s.shiftFixed;
    }
    final isTwo = widget.schedule.shiftSystem == ShiftSystem.twoShifts12h;
    return s.shiftShortName(isTwoShift: isTwo, index: idx);
  }

  bool _isInTempSelection(DateTime day) {
    final start = _rangeStart;
    if (start == null) return false;
    final end = _rangeEnd ?? start;
    return !day.isBefore(start) && !day.isAfter(end);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final shifts = widget.schedule.getShifts();
    final isTwo = widget.schedule.shiftSystem == ShiftSystem.twoShifts12h;
    final assignments = widget.schedule.calendarAssignments;

    // ترتيب الأيام يبدأ من السبت (مناسب لمصر والشرق الأوسط) أو الإثنين للإنجليزية.
    final firstWeekdayOfGrid = isEn ? DateTime.monday : DateTime.saturday;
    final headerLabels = isEn
        ? ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
        : ['سبت', 'أحد', 'إثن', 'ثلا', 'أرب', 'خمي', 'جمع'];

    final firstOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month);
    final daysInMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + 1,
      0,
    ).day;
    final leadingBlanks = (firstOfMonth.weekday - firstWeekdayOfGrid + 7) % 7;

    final maxShift = widget.schedule.shiftSystem.shiftCount - 1;
    final activeSelectionIndex = _selectedShiftIndex < 0
        ? -1
        : _selectedShiftIndex.clamp(0, maxShift);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.date_range_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isEn
                      ? 'Calendar Shift Range'
                      : 'تحديد مدى الوردية من التقويم',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isEn
                ? 'Tap a start day and end day, choose a shift (or Day Off), then tap Apply.'
                : 'اضغط على يوم البداية ثم يوم النهاية، واختر الوردية (أو إجازة) ثم اضغط «تطبيق المدى».',
            style: TextStyle(
              fontSize: 11.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),

          // شريط تنقّل الأشهر
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(-1),
                icon: Icon(
                  isEn
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                ),
              ),
              Text(
                formatMonthTitle(_displayedMonth, isEn: isEn),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(1),
                icon: Icon(
                  isEn
                      ? Icons.chevron_right_rounded
                      : Icons.chevron_left_rounded,
                ),
              ),
            ],
          ),

          // عناوين أيام الأسبوع
          Row(
            children: headerLabels
                .map(
                  (lbl) => Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          lbl,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),

          // شبكة أيام الشهر
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1.05,
              mainAxisSpacing: 4,
              crossAxisSpacing: 2,
            ),
            itemCount: leadingBlanks + daysInMonth,
            itemBuilder: (context, index) {
              if (index < leadingBlanks) {
                return const SizedBox.shrink();
              }
              final dayNum = index - leadingBlanks + 1;
              final date = DateTime(
                _displayedMonth.year,
                _displayedMonth.month,
                dayNum,
              );
              final isToday = isSameDay(date, DateTime.now());
              final selected = _isInTempSelection(date);
              final isEdge =
                  (_rangeStart != null && isSameDay(date, _rangeStart!)) ||
                  (_rangeEnd != null && isSameDay(date, _rangeEnd!));
              final assigned = widget.schedule.assignmentForDate(date);
              final dotColor = assigned != null
                  ? _colorForShiftIndex(assigned.shiftIndex)
                  : null;

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _onTapDay(date),
                child: Container(
                  decoration: BoxDecoration(
                    color: selected
                        ? (isEdge
                              ? AppColors.primary
                              : AppColors.primary.withValues(alpha: 0.22))
                        : (dotColor != null
                              ? dotColor.withValues(alpha: 0.16)
                              : Colors.transparent),
                    borderRadius: BorderRadius.circular(10),
                    border: isToday && !selected
                        ? Border.all(color: AppColors.primary, width: 1.4)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: (isEdge || isToday || assigned != null)
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: isEdge ? Colors.white : null,
                        ),
                      ),
                      if (dotColor != null && !isEdge)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),

          // اختيار نوع الوردية للمدى المحدد
          if (_rangeStart != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEn
                        ? 'Selected: ${formatIsoDateKey(_rangeStart!)}${_rangeEnd != null ? ' → ${formatIsoDateKey(_rangeEnd!)}' : ''}'
                        : 'المدى المحدد: ${formatIsoDateKey(_rangeStart!)}${_rangeEnd != null ? ' إلى ${formatIsoDateKey(_rangeEnd!)}' : ''}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ...shifts.map(
                        (shift) => ChoiceChip(
                          label: Text(
                            widget.schedule.shiftSystem == ShiftSystem.fixed
                                ? s.shiftFixed
                                : s.shiftShortName(
                                    isTwoShift: isTwo,
                                    index: shift.index,
                                  ),
                          ),
                          selected: activeSelectionIndex == shift.index,
                          selectedColor: _colorForShiftIndex(
                            shift.index,
                          ).withValues(alpha: 0.25),
                          onSelected: (_) =>
                              setState(() => _selectedShiftIndex = shift.index),
                        ),
                      ),
                      ChoiceChip(
                        label: Text(isEn ? 'Day Off' : 'إجازة'),
                        selected: activeSelectionIndex == -1,
                        selectedColor: Colors.blueGrey.withValues(alpha: 0.25),
                        onSelected: (_) =>
                            setState(() => _selectedShiftIndex = -1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: _saveRange,
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(isEn ? 'Apply Range' : 'تطبيق المدى'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => setState(() {
                          _rangeStart = null;
                          _rangeEnd = null;
                        }),
                        child: Text(s.cancel),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // قائمة المدد المحفوظة
          if (assignments.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              isEn
                  ? 'Saved ranges (${assignments.length}):'
                  : 'المدد المحفوظة (${assignments.length}):',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ...assignments.reversed.map((a) {
              final c = _colorForShiftIndex(a.shiftIndex);
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_labelForShiftIndex(a.shiftIndex, s)} • '
                        '${formatIsoDateKey(a.normalizedStart)}'
                        '${a.dayCount > 1 ? ' → ${formatIsoDateKey(a.normalizedEnd)}' : ''} '
                        '(${a.dayCount} ${isEn ? 'd' : 'يوم'})',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 17),
                      onPressed: () => _deleteAssignment(a.id),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
