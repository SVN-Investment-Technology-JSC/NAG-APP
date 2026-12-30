import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/models/fleet_models.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fuel_analysis.dart';

/// Colours of the journey (list numbers = map pins): moving blue, engine-on stop amber, engine-off stop grey.
const Map<PhaseKind, Color> kJourneyColor = {
  PhaseKind.moving: Color(0xFF2563EB),
  PhaseKind.standingOn: Color(0xFFF59E0B),
  PhaseKind.standingOff: Color(0xFF64748B),
  PhaseKind.standing: Color(0xFF94A3B8),
};

class JourneyStop {
  final int no;
  final LatLon pos;
  final PhaseKind kind;
  const JourneyStop(this.no, this.pos, this.kind);
}

class JourneyMove {
  final int no;
  final List<LatLon> path;
  const JourneyMove(this.no, this.path);
}

LatLng ll(LatLon p) => LatLng(p.lat, p.lon);

/// Hành trình trong khoảng đang xem (như FuelJourneyMap.tsx của web): đoạn chạy, chỗ dừng đánh số như danh sách,
/// sự kiện nhiên liệu, bãi / trạm. Chạm một ghim để chọn đoạn đó.
class FxFuelJourneyMap extends StatelessWidget {
  final List<JourneyMove> moves;
  final List<JourneyStop> stops;
  final List<FleetEvent> events;
  final List<FleetGeofence> places;
  final int? selected;
  final MapController controller;
  final ValueChanged<int> onSelect;
  final ValueChanged<String> onEvent;

  const FxFuelJourneyMap({
    super.key,
    required this.moves,
    required this.stops,
    required this.events,
    required this.places,
    required this.selected,
    required this.controller,
    required this.onSelect,
    required this.onEvent,
  });

  List<LatLng> get allPoints => [
        for (final m in moves) ...m.path.map(ll),
        for (final s in stops) ll(s.pos),
      ];

  Widget _pin(Color c, int n, bool on) => SizedBox(
        width: 30,
        height: 38,
        child: Stack(alignment: Alignment.topCenter, children: [
          Icon(Icons.location_on, size: on ? 40 : 34, color: c, shadows: const [Shadow(blurRadius: 3, color: Colors.black38)]),
          Padding(
            padding: EdgeInsets.only(top: on ? 7 : 6),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final pts = allPoints;
    final any = selected != null;
    final placed = events.where((e) => e.lat != null && e.lon != null).toList();
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: pts.isNotEmpty ? pts.first : const LatLng(17.49, 106.56),
        initialZoom: 13,
        initialCameraFit: pts.length > 1
            ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(36), maxZoom: 16)
            : null,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(urlTemplate: 'https://mt0.google.com/vt/lyrs=m&x={x}&y={y}&z={z}', userAgentPackageName: 'com.nguyenanh.nagapp'),
        CircleLayer(circles: [
          for (final g in places.where((g) => g.active && g.centerLat != null && g.centerLon != null))
            CircleMarker(
              point: LatLng(g.centerLat!, g.centerLon!),
              radius: g.radiusM ?? 100,
              useRadiusInMeter: true,
              color: const Color(0x1416A34A),
              borderColor: const Color(0xFF16A34A),
              borderStrokeWidth: 1.2,
            ),
        ]),
        PolylineLayer(polylines: [
          for (final m in moves.where((m) => m.path.length > 1))
            Polyline(
              points: m.path.map(ll).toList(),
              strokeWidth: m.no == selected ? 6 : 4,
              color: (m.no == selected ? const Color(0xFF1D4ED8) : const Color(0xFF3B82F6)).withValues(alpha: any && m.no != selected ? 0.35 : 0.95),
              borderStrokeWidth: 2,
              borderColor: Colors.white.withValues(alpha: any && m.no != selected ? 0.4 : 0.9),
            ),
        ]),
        MarkerLayer(markers: [
          for (final m in moves.where((m) => m.no == selected && m.path.isNotEmpty)) ...[
            Marker(point: ll(m.path.first), width: 16, height: 16, child: _dot(const Color(0xFF16A34A))),
            if (m.path.length > 1) Marker(point: ll(m.path.last), width: 16, height: 16, child: _dot(const Color(0xFFDC2626))),
          ],
          for (final e in placed)
            Marker(
              point: LatLng(e.lat!, e.lon!),
              width: 26,
              height: 26,
              child: GestureDetector(
                onTap: () => onEvent(e.id),
                child: Transform.rotate(
                  angle: 0.785,
                  child: Container(
                    decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(5), border: Border.all(color: Colors.white, width: 2)),
                    alignment: Alignment.center,
                    child: Transform.rotate(angle: -0.785, child: const Text('!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
                  ),
                ),
              ),
            ),
          // the selected stop is drawn last (on top)
          for (final s in [...stops.where((s) => s.no != selected), ...stops.where((s) => s.no == selected)])
            Marker(
              point: ll(s.pos),
              width: 30,
              height: 38,
              alignment: Alignment.topCenter,
              child: GestureDetector(onTap: () => onSelect(s.no), child: _pin(kJourneyColor[s.kind]!, s.no, s.no == selected)),
            ),
        ]),
      ],
    );
  }

  Widget _dot(Color c) => Container(
        decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
      );
}
