import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_controller.dart';
import '../services/geofence_engine.dart';
import '../services/wifi_service.dart';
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
  late final TextEditingController _wifiCtrl;

  late LatLng _selectedPoint;
  late double _radiusMeters;
  late GeofenceShape _shape;
  late List<LatLng> _polygonPoints;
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
    _wifiCtrl = TextEditingController(text: existing?.wifiSsid ?? '');

    _radiusMeters =
        existing?.radiusMeters ?? controller.settings.defaultRadiusMeters;
    _shape = existing?.shape ?? GeofenceShape.circle;
    _polygonPoints = existing != null
        ? existing.polygonPoints
              .map((p) => LatLng(p.latitude, p.longitude))
              .toList()
        : <LatLng>[];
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
    _wifiCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _deleteCurrentLocation() async {
    final existing = widget.existing;
    if (existing == null) return;
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteLocationTitle),
        content: Text(s.deleteLocationBody(existing.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<AppController>().deleteLocation(existing.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _useCurrentWifi() async {
    final isEn = AppStrings.of(context).isEn;
    final ssid = await WifiService.getCurrentSsid();
    if (!mounted) return;
    if (ssid != null) {
      setState(() => _wifiCtrl.text = ssid);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEn ? 'Wi-Fi set to "$ssid" ✓' : 'تم حفظ شبكة Wi-Fi: «$ssid» ✓',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEn
                ? 'Could not detect Wi-Fi name. Ensure Wi-Fi & Location are enabled.'
                : 'تعذّر قراءة اسم الشبكة. تأكد من تشغيل Wi-Fi وصلاحية الموقع.',
          ),
        ),
      );
    }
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

  void _onMapTap(LatLng point) {
    if (_shape == GeofenceShape.polygon) {
      setState(() => _polygonPoints = [..._polygonPoints, point]);
    } else {
      _updatePoint(point);
    }
  }

  void _undoPolygonPoint() {
    if (_polygonPoints.isEmpty) return;
    setState(
      () => _polygonPoints = _polygonPoints.sublist(0, _polygonPoints.length - 1),
    );
  }

  void _clearPolygonPoints() {
    setState(() => _polygonPoints = []);
  }

  double _zoomForRadius(double radius) {
    if (radius <= 100) return 17.0;
    if (radius <= 200) return 16.0;
    if (radius <= 400) return 15.0;
    if (radius <= 700) return 14.3;
    return 13.7;
  }

  Future<void> _useCurrentGps({bool addAsPolygonVertex = false}) async {
    final s = AppStrings.of(context);
    setState(() => _locating = true);
    final pos = await context.read<AppController>().fetchCurrentPosition();
    if (!mounted) return;
    setState(() => _locating = false);

    if (pos != null) {
      final point = LatLng(pos.latitude, pos.longitude);
      if (addAsPolygonVertex && _shape == GeofenceShape.polygon) {
        setState(() => _polygonPoints = [..._polygonPoints, point]);
        _mapController.move(point, 17.0);
      } else {
        _updatePoint(point, moveMap: true);
      }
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
    final pt = LatLng(lat, lng);
    if (_shape == GeofenceShape.polygon) {
      setState(() => _polygonPoints = [..._polygonPoints, pt]);
      _mapController.move(pt, 17.0);
    } else {
      _updatePoint(pt, moveMap: true);
    }
  }

  Future<void> _save() async {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_shape == GeofenceShape.polygon && _polygonPoints.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEn
                ? 'Please tap at least 3 points on the map to outline the geofence area.'
                : 'من فضلك حدد 3 نقاط على الأقل على الخريطة لرسم حدود موقع العمل.',
          ),
        ),
      );
      return;
    }

    final geoPoints = _polygonPoints
        .map((p) => GeoPoint(latitude: p.latitude, longitude: p.longitude))
        .toList();

    var centerLat = _selectedPoint.latitude;
    var centerLng = _selectedPoint.longitude;
    var savedRadius = _radiusMeters;

    if (_shape == GeofenceShape.polygon) {
      final bounds = GeofenceEngine.boundingCircle(geoPoints);
      centerLat = bounds.latitude;
      centerLng = bounds.longitude;
      savedRadius = bounds.radiusMeters;
    }

    final wifiTrimmed = _wifiCtrl.text.trim();
    final existing = widget.existing;
    final location = WorkLocation(
      id: existing?.id ?? const Uuid().v4(),
      name: _nameCtrl.text.trim(),
      latitude: centerLat,
      longitude: centerLng,
      radiusMeters: savedRadius,
      shape: _shape,
      polygonPoints: _shape == GeofenceShape.polygon ? geoPoints : const [],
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
      wifiSsid: wifiTrimmed.isEmpty ? null : wifiTrimmed,
    );

    await context.read<AppController>().saveLocation(location);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _shape == GeofenceShape.polygon
              ? (isEn
                    ? 'Saved "${location.name}" as polygon geofence (${geoPoints.length} points) ✓'
                    : 'تم حفظ «${location.name}» بسياج جغرافي مضلع (${geoPoints.length} نقاط) ✓')
              : s.locationSavedSnack(
                  location.name,
                  location.radiusMeters.round(),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEn = s.isEn;
    final isEditing = widget.existing != null;
    final isPolygon = _shape == GeofenceShape.polygon;
    final needsRepeatConfig =
        (_notifyOnEnter && _enterAlertMode == AlertMode.repeatingAlarm) ||
        (_notifyOnExit && _exitAlertMode == AlertMode.repeatingAlarm);

    final geoPoints = _polygonPoints
        .map((p) => GeoPoint(latitude: p.latitude, longitude: p.longitude))
        .toList();
    final polyArea = isPolygon
        ? GeofenceEngine.polygonAreaSquareMeters(geoPoints)
        : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? s.editLocationTitle : s.addLocationTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (isEditing)
            IconButton(
              tooltip: s.delete,
              color: AppColors.danger,
              onPressed: _deleteCurrentLocation,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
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

            // --- اختيار شكل السياج الجغرافي (دائرة أو مضلع محدد بالخريطة) ---
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEn ? 'Geofence Shape' : 'طريقة تحديد نطاق العمل (Geofence)',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<GeofenceShape>(
                        segments: [
                          ButtonSegment(
                            value: GeofenceShape.circle,
                            icon: const Icon(Icons.radio_button_unchecked_rounded),
                            label: Text(isEn ? 'Circle' : 'دائرة'),
                          ),
                          ButtonSegment(
                            value: GeofenceShape.polygon,
                            icon: const Icon(Icons.polyline_rounded),
                            label: Text(
                              isEn ? 'Outline Area' : 'تحديد الحدود (مضلع)',
                            ),
                          ),
                        ],
                        selected: {_shape},
                        onSelectionChanged: (sel) =>
                            setState(() => _shape = sel.first),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // --- الخريطة التفاعلية ---
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 310,
                    child: Stack(
                      children: [
                        FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: _polygonPoints.isNotEmpty
                                ? _polygonPoints.first
                                : _selectedPoint,
                            initialZoom: isPolygon
                                ? 16.5
                                : _zoomForRadius(_radiusMeters),
                            onTap: (_, point) => _onMapTap(point),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName:
                                  'com.basma.reminder.basma_reminder',
                            ),
                            if (!isPolygon)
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
                            if (isPolygon && _polygonPoints.length >= 2)
                              PolygonLayer(
                                polygons: [
                                  Polygon(
                                    points: _polygonPoints,
                                    color: AppColors.primary.withValues(
                                      alpha: 0.24,
                                    ),
                                    borderColor: AppColors.primary,
                                    borderStrokeWidth: 3.0,
                                  ),
                                ],
                              ),
                            if (isPolygon && _polygonPoints.length == 2)
                              PolylineLayer(
                                polylines: [
                                  Polyline(
                                    points: _polygonPoints,
                                    color: AppColors.primary,
                                    strokeWidth: 3.0,
                                  ),
                                ],
                              ),
                            MarkerLayer(
                              markers: isPolygon
                                  ? [
                                      for (
                                        var i = 0;
                                        i < _polygonPoints.length;
                                        i++
                                      )
                                        Marker(
                                          point: _polygonPoints[i],
                                          width: 30,
                                          height: 30,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: AppColors.danger,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 2,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              '${i + 1}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ]
                                  : [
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
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              isPolygon
                                  ? (isEn
                                        ? 'Tap corners to outline area (${_polygonPoints.length} pts)'
                                        : 'اضغط على زوايا المكان لرسم الحدود (${_polygonPoints.length} نقاط)')
                                  : s.tapMapHint,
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
                            onPressed: _locating
                                ? null
                                : () => _useCurrentGps(
                                    addAsPolygonVertex: false,
                                  ),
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
                        if (isPolygon) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _polygonPoints.length >= 3
                                      ? (isEn
                                            ? '${_polygonPoints.length} points • Area ≈ ${polyArea.round()} m²'
                                            : '${_polygonPoints.length} نقاط • المساحة ≈ ${polyArea.round()} م²')
                                      : (isEn
                                            ? 'Add at least 3 points (${_polygonPoints.length}/3)'
                                            : 'أضف 3 نقاط على الأقل (${_polygonPoints.length}/3)'),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                  ),
                                  onPressed: _polygonPoints.isEmpty
                                      ? null
                                      : _undoPolygonPoint,
                                  icon: const Icon(Icons.undo_rounded, size: 18),
                                  label: Text(isEn ? 'Undo' : 'تراجع'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    foregroundColor: AppColors.danger,
                                  ),
                                  onPressed: _polygonPoints.isEmpty
                                      ? null
                                      : _clearPolygonPoints,
                                  icon: const Icon(
                                    Icons.clear_all_rounded,
                                    size: 18,
                                  ),
                                  label: Text(isEn ? 'Clear' : 'مسح'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              onPressed: _locating
                                  ? null
                                  : () => _useCurrentGps(
                                      addAsPolygonVertex: true,
                                    ),
                              icon: const Icon(
                                Icons.add_location_alt_rounded,
                                size: 18,
                              ),
                              label: Text(
                                isEn
                                    ? 'Add Current GPS Point as Corner'
                                    : 'إضافة موقعي الحالي كزاوية',
                              ),
                            ),
                          ),
                        ] else ...[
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
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (!isPolygon) ...[
              const SizedBox(height: 16),
              // --- نصف القطر (لوضع الدائرة) ---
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
            ],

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

            // --- جدول الدوام والورديات والتقويم ---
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

            const SizedBox(height: 16),

            // --- شبكة Wi-Fi الشغل (اختياري لدقة أعلى داخل المباني) ---
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.wifi_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isEn
                              ? 'Workplace Wi-Fi (Optional)'
                              : 'شبكة Wi-Fi العمل (اختياري)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isEn
                          ? 'Improves indoor accuracy when GPS signal is weak inside buildings.'
                          : 'يساعد في رصد وصولك بدقة داخل المباني والمصانع عند ضعف إشارة GPS.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _wifiCtrl,
                      decoration: InputDecoration(
                        labelText: isEn
                            ? 'Wi-Fi Name (SSID)'
                            : 'اسم شبكة Wi-Fi (SSID)',
                        hintText: isEn ? 'e.g. Company_Office' : 'مثال: Office_WiFi',
                        prefixIcon: const Icon(Icons.router_rounded),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _useCurrentWifi,
                        icon: const Icon(Icons.wifi_find_rounded, size: 18),
                        label: Text(
                          isEn
                              ? 'Use Current Wi-Fi Network'
                              : 'استخدام شبكة Wi-Fi الحالية',
                        ),
                      ),
                    ),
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
            if (isEditing) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                ),
                onPressed: _deleteCurrentLocation,
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(isEn ? 'Delete Work Location' : 'حذف موقع العمل'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
