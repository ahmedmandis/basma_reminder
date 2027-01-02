import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_controller.dart';
import '../services/report_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// تقويم تفاعلي لتحديد مدى أيام الورديات + مولّد تدوير تلقائي (Auto-Rotation).
class ShiftCalendarWidget extends StatefulWidget {
  final WorkSchedule schedule;
  final ValueChanged<WorkSchedule> onChanged;

  const ShiftCalendarWidget({
    super.key,
    required this.schedule,
    required this.onChanged,
  });

  /// يولّد تعيينات تدوير ورديات تلقائي انطلاقاً من [startDate] لعدد [totalDays].
  /// عناصر [pattern]: `0..2` = رقم الوردية، `-1` = إجازة (Day Off).
  static List<ShiftAssignment> buildRotationAssignments({
    required DateTime startDate,
    required int totalDays,
    required List<int> pattern,
  }) {
    if (pattern.isEmpty || totalDays <= 0) return const [];
    final base = DateTime(startDate.year, startDate.month, startDate.day);
    final result = <ShiftAssignment>[];

    int i = 0;
    while (i < totalDays) {
      final shiftIdx = pattern[i % pattern.length];
      final runStart = base.add(Duration(days: i));
      int runEndIdx = i;
      while (runEndIdx + 1 < totalDays &&
          pattern[(runEndIdx + 1) % pattern.length] == shiftIdx) {
        runEndIdx++;
      }
      final runEnd = base.add(Duration(days: runEndIdx));
      result.add(
        ShiftAssignment(
          id: const Uuid().v4(),
          startDate: runStart,
          endDate: runEnd,
          shiftIndex: shiftIdx,
        ),
      );
      i = runEndIdx + 1;
    }
    return result;
  }

  /// يولّد تناوب ورديات شهري كل 10 أيام انطلاقاً من [cycleStartDay] (من 1 إلى 10، الافتراضي 2).
  /// مثال عند 2: **2–11** ثم **12–21** ثم **22–1 (الشهر التالي)**.
  /// مثال عند 1: **1–10** ثم **11–20** ثم **21–آخر الشهر**.
  static List<ShiftAssignment> buildMonthDay10Rotation({
    required int year,
    required int month,
    required int monthsCount,
    required int startingShiftIndex,
    required int shiftCount,
    bool reverseOrder = false,
    int cycleStartDay = 2,
  }) {
    if (monthsCount <= 0 || shiftCount <= 0) return const [];
    final safeStartDay = cycleStartDay.clamp(1, 10);
    final result = <ShiftAssignment>[];
    var curShift = ((startingShiftIndex % shiftCount) + shiftCount) % shiftCount;
    final step = reverseOrder ? (shiftCount - 1) : 1;

    for (var m = 0; m < monthsCount; m++) {
      final base = DateTime(year, month + m, 1);

      result.add(
        ShiftAssignment(
          id: const Uuid().v4(),
          startDate: DateTime(base.year, base.month, safeStartDay),
          endDate: DateTime(base.year, base.month, safeStartDay + 9),
          shiftIndex: curShift,
        ),
      );
      curShift = (curShift + step) % shiftCount;

      result.add(
        ShiftAssignment(
          id: const Uuid().v4(),
          startDate: DateTime(base.year, base.month, safeStartDay + 10),
          endDate: DateTime(base.year, base.month, safeStartDay + 19),
          shiftIndex: curShift,
        ),
      );
      curShift = (curShift + step) % shiftCount;

      result.add(
        ShiftAssignment(
          id: const Uuid().v4(),
          startDate: DateTime(base.year, base.month, safeStartDay + 20),
          endDate: DateTime(base.year, base.month + 1, safeStartDay - 1),
          shiftIndex: curShift,
        ),
      );
      curShift = (curShift + step) % shiftCount;
    }

    return result;
  }

  /// يرتّب المدد للعرض بحيث تظهر:
  /// 1) الوردية الحالية (الشغالة اليوم) أولاً
  /// 2) ثم الورديات القادمة بالترتيب الزمني (الأقرب فالأبعد)
  /// 3) ثم الورديات المنتهية في الآخر (الأحدث انتهاءً أولاً)
  static List<ShiftAssignment> sortAssignmentsForDisplay(
    List<ShiftAssignment> assignments, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);

    int bucketOf(ShiftAssignment a) {
      final start = a.normalizedStart;
      final end = a.normalizedEnd;
      if (!today.isBefore(start) && !today.isAfter(end)) return 0; // حالية
      if (start.isAfter(today)) return 1; // قادمة
      return 2; // منتهية
    }

    final sorted = [...assignments];
    sorted.sort((a, b) {
      final ba = bucketOf(a);
      final bb = bucketOf(b);
      if (ba != bb) return ba.compareTo(bb);
      if (ba == 2) {
        final endCmp = b.normalizedEnd.compareTo(a.normalizedEnd);
        if (endCmp != 0) return endCmp;
        return b.normalizedStart.compareTo(a.normalizedStart);
      }
      final startCmp = a.normalizedStart.compareTo(b.normalizedStart);
      if (startCmp != 0) return startCmp;
      return a.normalizedEnd.compareTo(b.normalizedEnd);
    });
    return sorted;
  }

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

  Future<void> _showAutoRotationSheet(BuildContext context) async {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final isTwo = widget.schedule.shiftSystem == ShiftSystem.twoShifts12h;
    final shiftCount = widget.schedule.shiftSystem.shiftCount;
    DateTime startDate = DateTime.now();
    int totalDays = 30;
    int presetIndex = 0; // 0 = 10-day monthly cycle
    AppController? controller;
    try {
      controller = context.read<AppController>();
    } catch (_) {}
    final savedSettings = controller?.settings;
    int startShiftFor10Day = (savedSettings?.rotationStartShiftIndex ?? 0)
        .clamp(0, shiftCount - 1);
    int monthsFor10Day = (savedSettings?.rotationMonthsCount ?? 3).clamp(1, 12);
    int cycleStartDay = (savedSettings?.rotationCycleStartDay ?? 2).clamp(
      1,
      10,
    );
    bool reverseOrder = savedSettings?.rotationReverseOrder ?? false;

    String month10CycleLabel(int startDay) {
      final p1End = startDay + 9;
      final p2Start = startDay + 10;
      final p2End = startDay + 19;
      final p3Start = startDay + 20;
      final p3End = startDay == 1
          ? (isEn ? 'end' : 'آخر الشهر')
          : '${startDay - 1}';
      return isEn
          ? '10-Day Cycle ($startDay–$p1End / $p2Start–$p2End / $p3Start–$p3End)'
          : 'تناوب 10 أيام بالشهر ($startDay–$p1End / $p2Start–$p2End / $p3Start–$p3End)';
    }

    final presets = isTwo
        ? <({String label, List<int> pattern, bool isMonth10})>[
            (
              label: month10CycleLabel(cycleStartDay),
              pattern: const [],
              isMonth10: true,
            ),
            (
              label: isEn ? '2 Day / 2 Night / 2 Off' : '2 نهار / 2 ليل / 2 إجازة',
              pattern: [0, 0, 1, 1, -1, -1],
              isMonth10: false,
            ),
            (
              label: isEn ? '4 Work (Day) / 2 Off' : '4 عمل (نهار) / 2 راحة',
              pattern: [0, 0, 0, 0, -1, -1],
              isMonth10: false,
            ),
            (
              label: isEn ? '7 Day / 7 Night' : 'أسبوع نهار / أسبوع ليل',
              pattern: [0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1],
              isMonth10: false,
            ),
          ]
        : <({String label, List<int> pattern, bool isMonth10})>[
            (
              label: month10CycleLabel(cycleStartDay),
              pattern: const [],
              isMonth10: true,
            ),
            (
              label: isEn
                  ? '2 Morn / 2 Eve / 2 Night / 2 Off'
                  : '2 صباحي / 2 مسائي / 2 ليلي / 2 إجازة',
              pattern: [0, 0, 1, 1, 2, 2, -1, -1],
              isMonth10: false,
            ),
            (
              label: isEn
                  ? 'Week Morn / Week Eve / Week Night'
                  : 'أسبوع صباحي / أسبوع مسائي / أسبوع ليلي',
              pattern: [
                0, 0, 0, 0, 0, 0, 0,
                1, 1, 1, 1, 1, 1, 1,
                2, 2, 2, 2, 2, 2, 2,
              ],
              isMonth10: false,
            ),
            (
              label: isEn ? '4 Morning / 2 Off' : '4 صباحي / 2 راحة',
              pattern: [0, 0, 0, 0, -1, -1],
              isMonth10: false,
            ),
          ];

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isMonth10Selected = presets[presetIndex].isMonth10;
          return SafeArea(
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
                    isEn ? 'Auto-Rotation Generator' : 'تدوير الورديات التلقائي',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isEn
                        ? 'Fill your calendar automatically with a repeating shift cycle.'
                        : 'املأ التقويم تلقائياً بنمط تدوير ورديات متكرر بضغطة زر.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(presets.length, (i) {
                    final selected = presetIndex == i;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: selected
                                ? AppColors.primary
                                : Colors.grey.shade300,
                            width: selected ? 1.6 : 1,
                          ),
                        ),
                        tileColor: selected
                            ? AppColors.primary.withValues(alpha: 0.08)
                            : null,
                        leading: Icon(
                          selected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: selected ? AppColors.primary : Colors.grey,
                        ),
                        title: Text(
                          presets[i].isMonth10
                              ? month10CycleLabel(cycleStartDay)
                              : presets[i].label,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onTap: () => setModalState(() => presetIndex = i),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  if (isMonth10Selected) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isEn
                                ? 'Shift cycle start day of month:'
                                : 'يوم بداية الوردية في الشهر:',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        DropdownButton<int>(
                          value: cycleStartDay,
                          items: List.generate(10, (i) => i + 1)
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(isEn ? 'Day $d' : 'يوم $d'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() => cycleStartDay = v);
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isEn
                          ? 'Shift starting on day $cycleStartDay of ${_displayedMonth.month}/${_displayedMonth.year}:'
                          : 'الوردية التي تبدأ يوم $cycleStartDay من شهر ${_displayedMonth.month}/${_displayedMonth.year}:',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (var idx = 0; idx < shiftCount; idx++)
                          ChoiceChip(
                            label: Text(
                              s.shiftShortName(isTwoShift: isTwo, index: idx),
                            ),
                            selected: startShiftFor10Day == idx,
                            onSelected: (_) =>
                                setModalState(() => startShiftFor10Day = idx),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isEn ? 'Number of months:' : 'عدد الشهور:',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DropdownButton<int>(
                          value: monthsFor10Day,
                          items: [1, 2, 3, 6, 12]
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(isEn ? '$m mo' : '$m شهر'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() => monthsFor10Day = v);
                            }
                          },
                        ),
                      ],
                    ),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: startDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2030),
                              );
                              if (picked != null) {
                                setModalState(() => startDate = picked);
                              }
                            },
                            icon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 17,
                            ),
                            label: Text(
                              '${isEn ? 'From' : 'من'}: ${formatIsoDateKey(startDate)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<int>(
                          value: totalDays,
                          items: [14, 30, 60, 90, 180]
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(isEn ? '$d days' : '$d يوم'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModalState(() => totalDays = v);
                          },
                        ),
                      ],
                    ),
                  if (!isTwo && shiftCount == 3) ...[
                    const SizedBox(height: 12),
                    Text(
                      isEn ? 'Rotation order:' : 'ترتيب دوران الورديات:',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(
                            isEn ? 'M → E → N' : 'ص ← م ← ل',
                          ),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(
                            isEn ? 'M → N → E' : 'ص ← ل ← م (عكسي)',
                          ),
                        ),
                      ],
                      selected: {reverseOrder},
                      onSelectionChanged: (sel) =>
                          setModalState(() => reverseOrder = sel.first),
                    ),
                  ],
                  if (isMonth10Selected) ...[
                    const SizedBox(height: 8),
                    Text(
                      () {
                        final step = (!isTwo && shiftCount == 3 && reverseOrder)
                            ? (shiftCount - 1)
                            : 1;
                        final s0 = s.shiftShortName(
                          isTwoShift: isTwo,
                          index: startShiftFor10Day,
                        );
                        final s1 = s.shiftShortName(
                          isTwoShift: isTwo,
                          index: (startShiftFor10Day + step) % shiftCount,
                        );
                        final s2 = s.shiftShortName(
                          isTwoShift: isTwo,
                          index: (startShiftFor10Day + step * 2) % shiftCount,
                        );
                        final p3End = cycleStartDay == 1
                            ? (isEn ? 'end' : 'آخر الشهر')
                            : '${cycleStartDay - 1}';
                        final p1 = '$cycleStartDay–${cycleStartDay + 9}';
                        final p2 = '${cycleStartDay + 10}–${cycleStartDay + 19}';
                        final p3 = '${cycleStartDay + 20}–$p3End';
                        return isEn
                            ? '$p1: $s0 → $p2: $s1 → $p3: $s2'
                            : '$p1: $s0 ← $p2: $s1 ← $p3: $s2';
                      }(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () {
                      final rawPattern = presets[presetIndex].pattern;
                      final effectivePattern =
                          (!isTwo && shiftCount == 3 && reverseOrder)
                          ? rawPattern
                                .map((v) => v == 1 ? 2 : (v == 2 ? 1 : v))
                                .toList()
                          : rawPattern;
                      final generated = isMonth10Selected
                          ? ShiftCalendarWidget.buildMonthDay10Rotation(
                              year: _displayedMonth.year,
                              month: _displayedMonth.month,
                              monthsCount: monthsFor10Day,
                              startingShiftIndex: startShiftFor10Day,
                              shiftCount: shiftCount,
                              reverseOrder: reverseOrder,
                              cycleStartDay: cycleStartDay,
                            )
                          : ShiftCalendarWidget.buildRotationAssignments(
                              startDate: startDate,
                              totalDays: totalDays,
                              pattern: effectivePattern,
                            );
                      widget.onChanged(
                        widget.schedule.copyWith(
                          calendarAssignments: [
                            ...widget.schedule.calendarAssignments,
                            ...generated,
                          ],
                        ),
                      );
                      if (controller != null) {
                        controller.updateSettings(
                          controller.settings.copyWith(
                            rotationCycleStartDay: cycleStartDay,
                            rotationReverseOrder: reverseOrder,
                            rotationMonthsCount: monthsFor10Day,
                            rotationStartShiftIndex: startShiftFor10Day,
                          ),
                        );
                      }
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(
                      isMonth10Selected
                          ? (isEn
                                ? 'Generate $monthsFor10Day Month(s)'
                                : 'ملء التقويم ($monthsFor10Day شهر)')
                          : (isEn
                                ? 'Generate $totalDays Days'
                                : 'ملء التقويم ($totalDays يوم)'),
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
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
              if (widget.schedule.shiftSystem != ShiftSystem.fixed)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _showAutoRotationSheet(context),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                  label: Text(
                    isEn ? 'Auto-Rotate' : 'تدوير تلقائي',
                    style: const TextStyle(fontSize: 11.5),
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

          // قائمة المدد المحفوظة (الوردية الحالية أولاً ← ثم القادمة ← ثم المنتهية)
          if (assignments.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEn
                        ? 'Saved ranges (${assignments.length}):'
                        : 'المدد المحفوظة (${assignments.length}):',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () async {
                    try {
                      await ReportService.shareShiftIcsCalendar(
                        schedule: widget.schedule,
                        isEn: isEn,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isEn
                                  ? 'Export failed: $e'
                                  : 'تعذّر التصدير: $e',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.event_available_rounded, size: 15),
                  label: Text(
                    isEn ? '.ics' : 'تقويم .ics',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (() {
                  final now = DateTime.now();
                  final today = DateTime(now.year, now.month, now.day);
                  return assignments.any((a) => a.normalizedEnd.isBefore(today));
                }())
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.cleaning_services_rounded, size: 14),
                    label: Text(
                      isEn ? 'Clear expired' : 'مسح المنتهي',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () {
                      final now = DateTime.now();
                      final today = DateTime(now.year, now.month, now.day);
                      final kept = assignments
                          .where((a) => !a.normalizedEnd.isBefore(today))
                          .toList();
                      widget.onChanged(
                        widget.schedule.copyWith(calendarAssignments: kept),
                      );
                    },
                  ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    Icons.delete_sweep_rounded,
                    size: 14,
                    color: AppColors.danger,
                  ),
                  label: Text(
                    isEn ? 'Clear all' : 'مسح الكل',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.danger,
                    ),
                  ),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(
                          isEn
                              ? 'Clear all shift ranges?'
                              : 'مسح جميع المدد المحفوظة؟',
                        ),
                        content: Text(
                          isEn
                              ? 'This will remove all ${assignments.length} saved ranges from the calendar.'
                              : 'سيتم حذف جميع المدد المحفوظة (${assignments.length}) من التقويم نهائياً.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(s.cancel),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.danger,
                            ),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(isEn ? 'Clear' : 'مسح'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      widget.onChanged(
                        widget.schedule.copyWith(calendarAssignments: const []),
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...() {
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              return ShiftCalendarWidget.sortAssignmentsForDisplay(
                assignments,
                now: today,
              ).map((a) {
                final c = _colorForShiftIndex(a.shiftIndex);
                final isActive =
                    !today.isBefore(a.normalizedStart) &&
                    !today.isAfter(a.normalizedEnd);
                final isPast = a.normalizedEnd.isBefore(today);

                return Opacity(
                  opacity: isPast ? 0.6 : 1.0,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: isActive ? 0.2 : 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: isActive
                          ? Border.all(
                              color: c.withValues(alpha: 0.75),
                              width: 1.2,
                            )
                          : null,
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
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isActive
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isActive || isPast) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? c.withValues(alpha: 0.22)
                                  : Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isActive
                                  ? (isEn ? 'Now' : 'حالية')
                                  : (isEn ? 'Past' : 'منتهية'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isActive
                                    ? c
                                    : Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: () => _deleteAssignment(a.id),
                        ),
                      ],
                    ),
                  ),
                );
              });
            }(),
          ],
        ],
      ),
    );
  }
}
