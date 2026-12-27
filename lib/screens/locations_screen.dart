import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/app_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'location_editor_screen.dart';

class LocationsScreen extends StatelessWidget {
  const LocationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final s = AppStrings.of(context);
    final locations = controller.locations;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.locationsTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const LocationEditorScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add_location_alt_rounded),
        label: Text(s.addLocation),
      ),
      body: locations.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.map_outlined,
                      size: 64,
                      color: AppColors.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      s.noLocationsListTitle,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.noLocationsListSubtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
              itemCount: locations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final loc = locations[index];
                final dist = controller.distanceTo(loc);
                return _WorkLocationCard(
                  s: s,
                  location: loc,
                  distanceMeters: dist,
                  onToggle: (enabled) =>
                      controller.toggleLocationEnabled(loc.id, enabled),
                  onEdit: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => LocationEditorScreen(existing: loc),
                      ),
                    );
                  },
                  onDelete: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(s.deleteLocationTitle),
                        content: Text(s.deleteLocationBody(loc.name)),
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
                            child: Text(s.delete),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await controller.deleteLocation(loc.id);
                    }
                  },
                );
              },
            ),
    );
  }
}

class _WorkLocationCard extends StatelessWidget {
  final AppStrings s;
  final WorkLocation location;
  final double? distanceMeters;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _WorkLocationCard({
    required this.s,
    required this.location,
    required this.distanceMeters,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isEn = s.isEn;
    final muted = !location.isEnabled;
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
                    backgroundColor: (muted ? Colors.grey : AppColors.primary)
                        .withValues(alpha: 0.14),
                    foregroundColor: muted ? Colors.grey : AppColors.primary,
                    child: const Icon(Icons.apartment_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          location.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(value: location.isEnabled, onChanged: onToggle),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _ChipInfo(
                    icon: location.isPolygon
                        ? Icons.polyline_rounded
                        : Icons.radar_rounded,
                    text: location.isPolygon
                        ? (isEn
                              ? 'Polygon (${location.polygonPoints.length} pts)'
                              : 'مضلع (${location.polygonPoints.length} نقاط)')
                        : s.radiusChip(location.radiusMeters.round()),
                  ),
                  if (distanceMeters != null)
                    _ChipInfo(
                      icon: Icons.straighten_rounded,
                      text: s.distanceChip(
                        formatDistance(distanceMeters!, isEn: isEn),
                      ),
                    ),
                  if (location.notifyOnEnter)
                    _ChipInfo(
                      icon: location.enterAlertMode == AlertMode.repeatingAlarm
                          ? Icons.alarm_on_rounded
                          : Icons.notifications_rounded,
                      text:
                          '${s.enterPrefix}: ${s.alertModeLabel(location.enterAlertMode == AlertMode.repeatingAlarm)}',
                      color: AppColors.success,
                    ),
                  if (location.notifyOnExit)
                    _ChipInfo(
                      icon: location.exitAlertMode == AlertMode.repeatingAlarm
                          ? Icons.alarm_on_rounded
                          : Icons.notifications_rounded,
                      text:
                          '${s.exitPrefix}: ${s.alertModeLabel(location.exitAlertMode == AlertMode.repeatingAlarm)}',
                      color: AppColors.danger,
                    ),
                  if (location.useSchedule)
                    _ChipInfo(
                      icon: Icons.calendar_month_rounded,
                      text: location.customSchedule != null
                          ? location.customSchedule!.toSummary(isEn: isEn)
                          : s.globalScheduleBadge,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: onEdit,
                      icon: const Icon(
                        Icons.edit_location_alt_rounded,
                        size: 18,
                      ),
                      label: Text(s.editLocation),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      foregroundColor: AppColors.danger,
                    ),
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(s.delete),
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

class _ChipInfo extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  const _ChipInfo({required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: c),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}
