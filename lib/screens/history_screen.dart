import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_controller.dart';
import '../services/report_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _includeSimulated = true;
  String _searchQuery = '';
  String _activeFilter = 'all'; // all | enter | exit | late | pending | confirmed | photo
  final TextEditingController _searchCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _shiftMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
      );
    });
  }

  Future<String?> _pickProofPhoto(BuildContext ctx) async {
    final isEn = AppStrings.of(ctx).isEn;
    final source = await showModalBottomSheet<ImageSource>(
      context: ctx,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: Text(isEn ? 'Take Photo' : 'التقاط صورة بالكاميرا'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(isEn ? 'Choose from Gallery' : 'اختيار من المعرض'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return null;
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 80,
      );
      return file?.path;
    } catch (_) {
      return null;
    }
  }

  void _previewPhoto(BuildContext context, String path) {
    final file = File(path);
    if (!file.existsSync()) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: InteractiveViewer(
          child: Image.file(file, fit: BoxFit.contain),
        ),
      ),
    );
  }

  Future<void> _showManualPunchSheet(BuildContext context) async {
    final controller = context.read<AppController>();
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    AttendanceEventType eventType = AttendanceEventType.enter;
    WorkLocation? selectedLoc = controller.locations.isNotEmpty
        ? controller.locations.first
        : null;
    String? photoPath;
    final noteCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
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
                  s.manualPunchTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<AttendanceEventType>(
                  segments: [
                    ButtonSegment(
                      value: AttendanceEventType.enter,
                      label: Text(s.checkInPunch),
                      icon: const Icon(Icons.login_rounded),
                    ),
                    ButtonSegment(
                      value: AttendanceEventType.exit,
                      label: Text(s.checkOutPunch),
                      icon: const Icon(Icons.logout_rounded),
                    ),
                  ],
                  selected: {eventType},
                  onSelectionChanged: (sel) =>
                      setModalState(() => eventType = sel.first),
                ),
                if (controller.locations.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<WorkLocation>(
                    initialValue: selectedLoc,
                    decoration: InputDecoration(
                      labelText: s.locationDropdownLabel,
                    ),
                    items: controller.locations
                        .map(
                          (loc) => DropdownMenuItem(
                            value: loc,
                            child: Text(loc.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setModalState(() => selectedLoc = v),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: s.noteOptionalLabel,
                    hintText: s.noteHint,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await _pickProofPhoto(ctx);
                          if (p != null) setModalState(() => photoPath = p);
                        },
                        icon: const Icon(Icons.attach_file_rounded, size: 18),
                        label: Text(
                          photoPath != null
                              ? (isEn ? 'Change Photo' : 'تغيير الصورة')
                              : (isEn ? 'Attach Photo' : 'إرفاق صورة'),
                        ),
                      ),
                    ),
                    if (photoPath != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        color: AppColors.danger,
                        onPressed: () => setModalState(() => photoPath = null),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ],
                ),
                if (photoPath != null && File(photoPath!).existsSync()) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(photoPath!),
                      height: 110,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () async {
                    await controller.addManualPunch(
                      eventType: eventType,
                      location: selectedLoc,
                      note: noteCtrl.text.trim().isEmpty
                          ? null
                          : noteCtrl.text.trim(),
                      photoPath: photoPath,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: Text(s.savePunchBtn),
                ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
    noteCtrl.dispose();
  }

  /// نافذة تعديل وقت البصمة (التاريخ + الساعة + النوع + الحالة + الملاحظة + الصورة).
  Future<void> _showEditRecordSheet(
    BuildContext context,
    AttendanceRecord record,
  ) async {
    final controller = context.read<AppController>();
    final s = AppStrings.of(context);
    final isEn = s.isEn;

    DateTime editedTime = record.triggeredAt;
    AttendanceEventType eventType = record.eventType;
    AttendanceStatus status = record.status;
    String? photoPath = record.photoPath;
    bool clearedPhoto = false;
    final noteCtrl = TextEditingController(text: record.note ?? '');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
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
                Row(
                  children: [
                    const Icon(
                      Icons.edit_calendar_rounded,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isEn ? 'Edit Punch Time' : 'تعديل وقت البصمة',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  record.locationName,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: editedTime,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(
                              const Duration(days: 30),
                            ),
                          );
                          if (pickedDate == null) return;
                          setModalState(() {
                            editedTime = DateTime(
                              pickedDate.year,
                              pickedDate.month,
                              pickedDate.day,
                              editedTime.hour,
                              editedTime.minute,
                            );
                          });
                        },
                        icon: const Icon(
                          Icons.calendar_today_rounded,
                          size: 18,
                        ),
                        label: Text(
                          formatIsoDateKey(editedTime),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final pickedTime = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay.fromDateTime(editedTime),
                          );
                          if (pickedTime == null) return;
                          setModalState(() {
                            editedTime = DateTime(
                              editedTime.year,
                              editedTime.month,
                              editedTime.day,
                              pickedTime.hour,
                              pickedTime.minute,
                            );
                          });
                        },
                        icon: const Icon(Icons.access_time_rounded, size: 18),
                        label: Text(
                          formatTime12(editedTime, isEn: isEn),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<AttendanceEventType>(
                  segments: [
                    ButtonSegment(
                      value: AttendanceEventType.enter,
                      label: Text(s.checkInPunch),
                      icon: const Icon(Icons.login_rounded),
                    ),
                    ButtonSegment(
                      value: AttendanceEventType.exit,
                      label: Text(s.checkOutPunch),
                      icon: const Icon(Icons.logout_rounded),
                    ),
                  ],
                  selected: {eventType},
                  onSelectionChanged: (sel) =>
                      setModalState(() => eventType = sel.first),
                ),
                const SizedBox(height: 12),
                SegmentedButton<AttendanceStatus>(
                  segments: [
                    ButtonSegment(
                      value: AttendanceStatus.confirmed,
                      label: Text(s.confirmedStat),
                      icon: const Icon(Icons.check_circle_outline_rounded),
                    ),
                    ButtonSegment(
                      value: AttendanceStatus.pending,
                      label: Text(s.pendingStat),
                      icon: const Icon(Icons.hourglass_empty_rounded),
                    ),
                  ],
                  selected: {
                    status == AttendanceStatus.dismissed
                        ? AttendanceStatus.pending
                        : status,
                  },
                  onSelectionChanged: (sel) =>
                      setModalState(() => status = sel.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: s.noteOptionalLabel,
                    hintText: s.noteHint,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await _pickProofPhoto(ctx);
                          if (p != null) {
                            setModalState(() {
                              photoPath = p;
                              clearedPhoto = false;
                            });
                          }
                        },
                        icon: const Icon(Icons.photo_camera_rounded, size: 18),
                        label: Text(
                          photoPath != null
                              ? (isEn ? 'Change Photo' : 'تغيير الصورة')
                              : (isEn ? 'Attach Photo' : 'إرفاق صورة'),
                        ),
                      ),
                    ),
                    if (photoPath != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        color: AppColors.danger,
                        onPressed: () => setModalState(() {
                          photoPath = null;
                          clearedPhoto = true;
                        }),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ],
                ),
                if (photoPath != null && File(photoPath!).existsSync()) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(photoPath!),
                      height: 110,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () async {
                    final trimmedNote = noteCtrl.text.trim();
                    await controller.updateRecord(
                      recordId: record.id,
                      triggeredAt: editedTime,
                      confirmedAt: status == AttendanceStatus.confirmed
                          ? editedTime
                          : null,
                      status: status,
                      eventType: eventType,
                      note: trimmedNote.isEmpty ? null : trimmedNote,
                      photoPath: photoPath,
                      clearPhoto: clearedPhoto,
                    );
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isEn
                                ? 'Punch updated ✓'
                                : 'تم تعديل وقت البصمة بنجاح ✓',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: Text(s.saveChanges),
                ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final q = _searchQuery.trim().toLowerCase();
    final filtered = controller.records.where((r) {
      final sameMonth =
          r.triggeredAt.year == _selectedMonth.year &&
          r.triggeredAt.month == _selectedMonth.month;
      if (!sameMonth) return false;
      if (!_includeSimulated && r.isSimulated) return false;
      switch (_activeFilter) {
        case 'enter':
          if (r.eventType != AttendanceEventType.enter) return false;
          break;
        case 'exit':
          if (r.eventType != AttendanceEventType.exit) return false;
          break;
        case 'late':
          if (!r.isLate) return false;
          break;
        case 'pending':
          if (r.status != AttendanceStatus.pending) return false;
          break;
        case 'confirmed':
          if (r.status != AttendanceStatus.confirmed) return false;
          break;
        case 'photo':
          if (r.photoPath == null || r.photoPath!.isEmpty) return false;
          break;
      }
      if (q.isNotEmpty) {
        final hay =
            '${r.locationName} ${r.note ?? ''} ${formatIsoDateKey(r.triggeredAt)}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final uniqueDays = filtered
        .where((r) => !r.isSimulated)
        .map((r) => formatIsoDateKey(r.triggeredAt))
        .toSet()
        .length;
    final confirmedCount = filtered
        .where((r) => r.status == AttendanceStatus.confirmed)
        .length;
    final totalLateMinutes = filtered
        .where((r) => !r.isSimulated && r.isLate)
        .fold<int>(0, (sum, r) => sum + (r.lateMinutes ?? 0));
    final monthlySummary = ReportService.buildMonthlySummary(
      records: controller.records,
      settings: controller.settings,
      year: _selectedMonth.year,
      month: _selectedMonth.month,
    );

    final grouped = <String, List<AttendanceRecord>>{};
    for (final rec in filtered) {
      final key = formatIsoDateKey(rec.triggeredAt);
      grouped.putIfAbsent(key, () => []).add(rec);
    }
    final sortedDayKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.historyTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (controller.isBusy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            PopupMenuButton<String>(
              tooltip: isEn ? 'Export Report' : 'تصدير التقرير',
              icon: const Icon(Icons.file_download_rounded),
              onSelected: (choice) async {
                try {
                  if (choice == 'pdf') {
                    await ReportService.exportAndSharePdf(
                      summary: monthlySummary,
                      records: filtered,
                      settings: controller.settings,
                    );
                  } else if (choice == 'csv') {
                    await controller.exportRecordsCsv(
                      subset: filtered,
                      isEn: isEn,
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.exportFailed(e.toString()))),
                    );
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: AppColors.danger,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        isEn ? 'Export PDF Report' : 'تصدير تقرير PDF',
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'csv',
                  enabled: filtered.isNotEmpty,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.table_chart_rounded,
                        color: AppColors.success,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        isEn ? 'Export CSV (Excel)' : 'تصدير CSV (Excel)',
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showManualPunchSheet(context),
        icon: const Icon(Icons.fingerprint_rounded),
        label: Text(s.manualPunchFab),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => _shiftMonth(-1),
                    icon: Icon(
                      isEn
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                    ),
                  ),
                  Text(
                    formatMonthTitle(_selectedMonth, isEn: isEn),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    onPressed: () => _shiftMonth(1),
                    icon: Icon(
                      isEn
                          ? Icons.chevron_right_rounded
                          : Icons.chevron_left_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: s.workDaysStat,
                  value: '$uniqueDays',
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  label: s.confirmedStat,
                  value: '$confirmedCount',
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                  label: isEn ? 'Late (min)' : 'التأخير (د)',
                  value: '$totalLateMinutes',
                  color: totalLateMinutes > 0
                      ? AppColors.danger
                      : AppColors.success,
                ),
              ),
            ],
          ),
          if (monthlySummary.workDays > 0 || monthlySummary.dayOffDays > 0) ...[
            const SizedBox(height: 8),
            Card(
              color: AppColors.primary.withValues(alpha: 0.06),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.insights_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            isEn
                                ? 'Punctuality ${monthlySummary.punctualityPercent.round()}% • Worked ${formatDuration(monthlySummary.totalWorked, isEn: true)}'
                                : 'الالتزام ${monthlySummary.punctualityPercent.round()}% • ساعات العمل ${formatDuration(monthlySummary.totalWorked, isEn: false)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (monthlySummary.overtimeDuration > Duration.zero)
                          Text(
                            isEn
                                ? '+${formatDuration(monthlySummary.overtimeDuration, isEn: true)} OT'
                                : 'إضافي ${formatDuration(monthlySummary.overtimeDuration, isEn: false)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                      ],
                    ),
                    if (monthlySummary.hasRate) ...[
                      const SizedBox(height: 4),
                      Text(
                        isEn
                            ? 'Est. OT: +${monthlySummary.overtimePay.toStringAsFixed(1)} | Deduction: -${monthlySummary.lateDeduction.toStringAsFixed(1)} | Net: ${monthlySummary.netAdjustment >= 0 ? '+' : ''}${monthlySummary.netAdjustment.toStringAsFixed(1)} ${monthlySummary.currencySymbol}'
                            : 'الإضافي: +${monthlySummary.overtimePay.toStringAsFixed(1)} | الخصم: -${monthlySummary.lateDeduction.toStringAsFixed(1)} | الصافي: ${monthlySummary.netAdjustment >= 0 ? '+' : ''}${monthlySummary.netAdjustment.toStringAsFixed(1)} ${monthlySummary.currencySymbol}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: monthlySummary.netAdjustment >= 0
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                    ],
                    if (monthlySummary.missingCheckoutDays > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        isEn
                            ? '⚠ ${monthlySummary.missingCheckoutDays} day(s) missing check-out punch'
                            : '⚠ يوجد ${monthlySummary.missingCheckoutDays} يوم بدون بصمة انصراف',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              hintText: isEn
                  ? 'Search location, note, or date...'
                  : 'ابحث باسم الموقع أو الملاحظة أو التاريخ...',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final f in [
                  ('all', isEn ? 'All' : 'الكل'),
                  ('enter', isEn ? 'Check-in' : 'حضور'),
                  ('exit', isEn ? 'Check-out' : 'انصراف'),
                  ('late', isEn ? 'Late' : 'متأخر'),
                  ('pending', isEn ? 'Pending' : 'معلّق'),
                  ('confirmed', isEn ? 'Confirmed' : 'مؤكّد'),
                  ('photo', isEn ? 'With Photo' : 'بصورة'),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(f.$2, style: const TextStyle(fontSize: 12)),
                      selected: _activeFilter == f.$1,
                      onSelected: (_) => setState(() => _activeFilter = f.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              FilterChip(
                label: Text(s.showSimulatedChip),
                selected: _includeSimulated,
                onSelected: (v) => setState(() => _includeSimulated = v),
              ),
              if (filtered.isNotEmpty)
                TextButton.icon(
                  onPressed: () => controller.exportRecordsCsv(
                    subset: filtered,
                    isEn: isEn,
                  ),
                  icon: const Icon(Icons.table_view_rounded, size: 18),
                  label: Text(s.exportExcelCsv),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 52),
              child: Column(
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 56,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.noRecordsMonthTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.noRecordsMonthSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          else
            ...sortedDayKeys.map((key) {
              final dayRecords = grouped[key]!;
              final dayDate = dayRecords.first.triggeredAt;
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: 6,
                        right: 4,
                        left: 4,
                      ),
                      child: Text(
                        formatDate(dayDate, isEn: isEn),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < dayRecords.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _RecordRow(
                              s: s,
                              record: dayRecords[i],
                              onConfirm: () => controller.confirmRecordById(
                                dayRecords[i].id,
                              ),
                              onEdit: () =>
                                  _showEditRecordSheet(context, dayRecords[i]),
                              onPreviewPhoto: (p) => _previewPhoto(context, p),
                              onDelete: () =>
                                  controller.deleteRecord(dayRecords[i].id),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(label, style: const TextStyle(fontSize: 11.5)),
          ],
        ),
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  final AppStrings s;
  final AttendanceRecord record;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final ValueChanged<String> onPreviewPhoto;
  final VoidCallback onDelete;

  const _RecordRow({
    required this.s,
    required this.record,
    required this.onConfirm,
    required this.onEdit,
    required this.onPreviewPhoto,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isEn = s.isEn;
    final isEnter = record.eventType == AttendanceEventType.enter;
    final eventColor = isEnter ? AppColors.success : AppColors.danger;
    final statusColor = switch (record.status) {
      AttendanceStatus.confirmed => AppColors.success,
      AttendanceStatus.pending => AppColors.warning,
      AttendanceStatus.dismissed => Colors.grey,
    };
    final hasPhoto =
        record.photoPath != null && File(record.photoPath!).existsSync();

    return ListTile(
      onTap: onEdit,
      leading: CircleAvatar(
        backgroundColor: eventColor.withValues(alpha: 0.14),
        foregroundColor: eventColor,
        child: Icon(isEnter ? Icons.login_rounded : Icons.logout_rounded),
      ),
      title: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${record.eventType.shortLabel(isEn: isEn)} • ${formatTime12(record.triggeredAt, isEn: isEn)}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          if (isEnter && !record.isSimulated && record.lateMinutes != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (record.isLate ? AppColors.danger : AppColors.success)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                record.isLate
                    ? (isEn
                          ? 'Late ${record.lateMinutes}m'
                          : 'متأخر ${record.lateMinutes} د')
                    : (isEn ? 'On time' : 'منتظم'),
                style: TextStyle(
                  fontSize: 10.5,
                  color: record.isLate ? AppColors.danger : AppColors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (record.isSimulated)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                s.simulatedBadge,
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.purple,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${record.locationName}'
            '${record.distanceMeters != null ? ' • ${formatDistance(record.distanceMeters!, isEn: isEn)}' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            record.status == AttendanceStatus.confirmed &&
                    record.confirmedAt != null
                ? s.confirmedAtLabel(
                    formatTime12(record.confirmedAt!, isEn: isEn),
                  )
                : record.status.label(isEn: isEn),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
          if (record.note != null && record.note!.isNotEmpty)
            Text(
              record.note!,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          if (hasPhoto) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () => onPreviewPhoto(record.photoPath!),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(record.photoPath!),
                  height: 54,
                  width: 90,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (record.status == AttendanceStatus.pending)
            IconButton(
              tooltip: s.confirmPunchTooltip,
              color: AppColors.success,
              onPressed: onConfirm,
              icon: const Icon(Icons.check_circle_rounded, size: 22),
            ),
          IconButton(
            tooltip: isEn ? 'Edit time' : 'تعديل وقت البصمة',
            color: AppColors.primary,
            onPressed: onEdit,
            icon: const Icon(Icons.edit_rounded, size: 20),
          ),
          IconButton(
            tooltip: s.delete,
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}
