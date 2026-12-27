import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shift_schedule_editor.dart';

class LocationEditorScreen extends StatefulWidget {
  final WorkLocation? existing;

  const LocationEditorScreen({super.key, this.existing});

  @override
  State<LocationEditorScreen> createState() => _LocationEditorScreenState();
}

class _LocationEditorScreenState extends State<LocationEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mapController = MapController();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;

  late LatLng _selectedPoint;
  late double _radiusMeters;
  late bool _notifyOnEnter;
  late bool _notifyOnExit;
  late AlertMode _enterAlertMode;
  late AlertMode _exitAlertMode;
  late int _repeatIntervalMinutes;
  late int _maxRepeats;
  late bool _useSchedule;
  late bool _useCustomSchedule;
  late WorkSchedule _customSchedule;
  bool _locating = false;
  bool _showManualCoords = false;

  static const _radiusPresets = [50.0, 100.0, 150.0, 250.0, 500.0, 1000.0];
  static const _repeatOptions = [1, 2, 3, 5, 10];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final controller = context.read<AppController>();
    final pos = controller.currentPosition;

    _selectedPoint = existing != null
        ? LatLng(existing.latitude, existing.longitude)
        : (pos != null
              ? LatLng(pos.latitude, pos.longitude)
              : const LatLng(30.0444, 31.2357));

    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _latCtrl = TextEditingController(
      text: _selectedPoint.latitude.toStringAsFixed(6),
    );
    _lngCtrl = TextEditingController(
      text: _selectedPoint.longitude.toStringAsFixed(6),
    );

    _radiusMeters =
        existing?.radiusMeters ?? controller.settings.defaultRadiusMeters;
    _notifyOnEnter = existing?.notifyOnEnter ?? true;
    _notifyOnExit = existing?.notifyOnExit ?? true;
    _enterAlertMode = existing?.enterAlertMode ?? AlertMode.repeatingAlarm;
    _exitAlertMode = existing?.exitAlertMode ?? AlertMode.repeatingAlarm;
    _repeatIntervalMinutes = existing?.repeatIntervalMinutes ?? 2;
    _maxRepeats = existing?.maxRepeats ?? 10;
    _useSchedule = existing?.useSchedule ?? true;
    _useCustomSchedule = existing?.customSchedule != null;
    _customSchedule =
        existing?.customSchedule ?? controller.settings.globalSchedule;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _updatePoint(LatLng point, {bool moveMap = false}) {
    setState(() {
      _selectedPoint = point;
      _latCtrl.text = point.latitude.toStringAsFixed(6);
      _lngCtrl.text = point.longitude.toStringAsFixed(6);
    });
    if (moveMap) {
      _mapController.move(point, _zoomForRadius(_radiusMeters));
    }
  }

  double _zoomForRadius(double radius) {
    if (radius <= 100) return 17.0;
    if (radius <= 200) return 16.0;
    if (radius <= 400) return 15.0;
    if (radius <= 700) return 14.3;
    return 13.7;
  }

  Future<void> _useCurrentGps() async {
    final s = AppStrings.of(context);
    setState(() => _locating = true);
    final pos = await context.read<AppController>().fetchCurrentPosition();
    if (!mounted) return;
    setState(() => _locating = false);

    if (pos != null) {
      _updatePoint(LatLng(pos.latitude, pos.longitude), moveMap: true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.gpsError)));
    }
  }

  void _applyManualCoords() {
    final s = AppStrings.of(context);
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    if (lat == null ||
        lng == null ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.invalidCoords)));
      return;
    }
    _updatePoint(LatLng(lat, lng), moveMap: true);
  }

  Future<void> _save() async {
    final s = AppStrings.of(context);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final existing = widget.existing;
    final location = WorkLocation(
      id: existing?.id ?? const Uuid().v4(),
      name: _nameCtrl.text.trim(),
      latitude: _selectedPoint.latitude,
      longitude: _selectedPoint.longitude,
      radiusMeters: _radiusMeters,
      isEnabled: existing?.isEnabled ?? true,
      notifyOnEnter: _notifyOnEnter,
      notifyOnExit: _notifyOnExit,
      enterAlertMode: _enterAlertMode,
      exitAlertMode: _exitAlertMode,
      repeatIntervalMinutes: _repeatIntervalMinutes,
      maxRepeats: _maxRepeats,
      useSchedule: _useSchedule,
      customSchedule: _useSchedule && _useCustomSchedule
          ? _customSchedule
          : null,
      currentlyInside: existing?.currentlyInside ?? false,
      lastTransitionAt: existing?.lastTransitionAt,
    );

    await context.read<AppController>().saveLocation(location);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.locationSavedSnack(location.name, location.radiusMeters.round()),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final isEditing = widget.existing != null;
    final needsRepeatConfig =
        (_notifyOnEnter && _enterAlertMode == AlertMode.repeatingAlarm) ||
        (_notifyOnExit && _exitAlertMode == AlertMode.repeatingAlarm);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? s.editLocationTitle : s.addLocationTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: s.locationNameLabel,
                hintText: s.locationNameHint,
                prefixIcon: const Icon(Icons.apartment_rounded),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? s.locationNameRequired
                  : null,
            ),
            const SizedBox(height: 14),

            // --- الخريطة التفاعلية ---
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 290,
                    child: Stack(
                      children: [
                        FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: _selectedPoint,
                            initialZoom: _zoomForRadius(_radiusMeters),
                            onTap: (_, point) => _updatePoint(point),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName:
                                  'com.basma.reminder.basma_reminder',
                            ),
                            CircleLayer(
                              circles: [
                                CircleMarker(
                                  point: _selectedPoint,
                                  radius: _radiusMeters,
                                  useRadiusInMeter: true,
                                  color: AppColors.primary.withValues(
                                    alpha: 0.22,
                                  ),
                                  borderColor: AppColors.primary,
                                  borderStrokeWidth: 2.5,
                                ),
                              ],
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: _selectedPoint,
                                  width: 44,
                                  height: 44,
                                  child: const Icon(
                                    Icons.location_pin,
                                    color: AppColors.danger,
                                    size: 42,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              s.tapMapHint,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 12,
                          left: 12,
                          child: FloatingActionButton.small(
                            heroTag: 'gps_btn',
                            onPressed: _locating ? null : _useCurrentGps,
                            tooltip: s.currentGpsBtn,
                            child: _locating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${s.coordsLabel}: ${_selectedPoint.latitude.toStringAsFixed(5)}, ${_selectedPoint.longitude.toStringAsFixed(5)}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(
                                () => _showManualCoords = !_showManualCoords,
                              ),
                              child: Text(
                                _showManualCoords
                                    ? s.hideManualCoords
                                    : s.showManualCoords,
                              ),
                            ),
                          ],
                        ),
                        if (_showManualCoords) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _latCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: s.latLabel,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _lngCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: s.lngLabel,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: _applyManualCoords,
                                icon: const Icon(Icons.check_rounded),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _locating ? null : _useCurrentGps,
                            icon: const Icon(Icons.gps_fixed_rounded),
                            label: Text(s.currentGpsBtn),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // --- نصف القطر ---
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.radiusSectionTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            s.metersUnit(_radiusMeters.round()),
                            style: const TextStyle(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _radiusMeters,
                      min: 50,
                      max: 1000,
                      divisions: 19,
                      label: s.metersShort(_radiusMeters.round()),
                      onChanged: (v) => setState(() => _radiusMeters = v),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _radiusPresets.map((preset) {
                        final selected = (_radiusMeters - preset).abs() < 1;
                        return ChoiceChip(
                          label: Text(s.metersShort(preset.round())),
                          selected: selected,
                          onSelected: (_) {
                            setState(() => _radiusMeters = preset);
                            _mapController.move(
                              _selectedPoint,
                              _zoomForRadius(preset),
                            );
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // --- إعدادات تنبيه الوصول والمغادرة ---
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.alertStyleTitle,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.remindOnEnter,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      value: _notifyOnEnter,
                      onChanged: (v) => setState(() => _notifyOnEnter = v),
                    ),
                    if (_notifyOnEnter)
                      SegmentedButton<AlertMode>(
                        segments: [
                          ButtonSegment(
                            value: AlertMode.notification,
                            label: Text(s.alertModeLabel(false)),
                            icon: const Icon(Icons.notifications_outlined),
                          ),
                          ButtonSegment(
                            value: AlertMode.repeatingAlarm,
                            label: Text(s.alertModeLabel(true)),
                            icon: const Icon(Icons.alarm_on_rounded),
                          ),
                        ],
                        selected: {_enterAlertMode},
                        onSelectionChanged: (set) =>
                            setState(() => _enterAlertMode = set.first),
                      ),
                    const Divider(height: 26),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.remindOnExit,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      value: _notifyOnExit,
                      onChanged: (v) => setState(() => _notifyOnExit = v),
                    ),
                    if (_notifyOnExit)
                      SegmentedButton<AlertMode>(
                        segments: [
                          ButtonSegment(
                            value: AlertMode.notification,
                            label: Text(s.alertModeLabel(false)),
                            icon: const Icon(Icons.notifications_outlined),
                          ),
                          ButtonSegment(
                            value: AlertMode.repeatingAlarm,
                            label: Text(s.alertModeLabel(true)),
                            icon: const Icon(Icons.alarm_on_rounded),
                          ),
                        ],
                        selected: {_exitAlertMode},
                        onSelectionChanged: (set) =>
                            setState(() => _exitAlertMode = set.first),
                      ),
                    if (needsRepeatConfig) ...[
                      const Divider(height: 26),
                      Text(
                        s.repeatEveryLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: _repeatOptions.map((mins) {
                          return ChoiceChip(
                            label: Text(s.minutesShort(mins)),
                            selected: _repeatIntervalMinutes == mins,
                            onSelected: (_) =>
                                setState(() => _repeatIntervalMinutes = mins),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(s.maxRepeatsLabel),
                          DropdownButton<int>(
                            value: _maxRepeats,
                            items: [3, 5, 8, 10, 12]
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e,
                                    child: Text(s.repeatsCount(e)),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _maxRepeats = v);
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // --- جدول الدوام والورديات ---
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.followScheduleTitle,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        s.followScheduleSubtitle,
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: _useSchedule,
                      onChanged: (v) => setState(() => _useSchedule = v),
                    ),
                    if (_useSchedule) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.customBranchSchedule),
                        subtitle: Text(
                          _useCustomSchedule
                              ? _customSchedule.toSummary(isEn: isEn)
                              : s.usingGlobalSchedule,
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _useCustomSchedule,
                        onChanged: (v) =>
                            setState(() => _useCustomSchedule = v),
                      ),
                      if (_useCustomSchedule) ...[
                        const SizedBox(height: 8),
                        ShiftScheduleEditor(
                          schedule: _customSchedule,
                          compact: true,
                          showBuffers: false,
                          onChanged: (next) =>
                              setState(() => _customSchedule = next),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(isEditing ? s.saveChanges : s.saveAndEnable),
            ),
          ],
        ),
      ),
    );
  }
}
