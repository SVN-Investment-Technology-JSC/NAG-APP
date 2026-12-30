import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/models/fleet_models.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fuel_analysis.dart';

/// Phases carry where they were: a stop's place, a move's route, and the bãi / trạm it is in.
void main() {
  const a = (lat: 17.4700, lon: 106.6000); // Trạm A
  const site = (lat: 17.4400, lon: 106.6300);
  final places = [FleetGeofence(id: 'g1', name: 'Trạm A', centerLat: a.lat, centerLon: a.lon, radiusM: 150, active: true)];

  List<FuelRow> day() {
    final rows = <FuelRow>[];
    var t = 1000;
    void add(int n, LatLon from, LatLon to, {required double speed, required double rpm}) {
      for (var i = 0; i < n; i++) {
        final r = i / n;
        rows.add(FuelRow(
          ts: t,
          speed: speed,
          rpm: rpm,
          lat: from.lat + (to.lat - from.lat) * r,
          lon: from.lon + (to.lon - from.lon) * r,
        ));
        t += 30;
      }
    }

    add(20, a, a, speed: 0, rpm: 0); // 10 min parked at Trạm A, engine off
    add(40, a, site, speed: 40, rpm: 1600); // 20 min driving
    add(30, site, site, speed: 0, rpm: 900); // 15 min pouring, engine on
    return rows;
  }

  test('đoạn dừng / chạy có vị trí, gọi tên bãi trạm', () {
    final phases = derivePhases(day());
    expect(phases.map((p) => p.kind).toList(), [PhaseKind.standingOff, PhaseKind.moving, PhaseKind.standingOn]);

    final parked = phases[0];
    expect(placeAt(parked.stopPos, places)?.name, 'Trạm A');

    final drive = phases[1];
    expect(drive.path.length, greaterThan(10));
    expect(placeAt(drive.startPos, places)?.name, 'Trạm A');
    expect(drive.speedMax, 40);

    final pour = phases[2];
    expect(placeAt(pour.stopPos, places), isNull); // outside every yard
    expect(metres(pour.stopPos!, site), lessThan(5));
    expect(fmtPos(pour.stopPos), '17.44000, 106.63000');
    expect(mapsUrl(site), 'https://www.google.com/maps?q=17.440000,106.630000');
  });

  test('toạ độ 0 hoặc ngoài phạm vi là không có GPS', () {
    final s = FleetSeries.fromJson({
      'from': 0,
      'to': 60,
      'points': 2,
      'raw_points': 2,
      'sources': {'can': 2, 'vtracking': 0},
      'series': {
        'ts': [0, 30],
        'level_raw': [null, null],
        'level_filtered': [null, null],
        'fuel_rate_lph': [null, null],
        'total_fuel_l': [null, null],
        'rpm': [0, 0],
        'speed': [0, 0],
        'lat': [0, 95.0],
        'lon': [0, 106.6],
      },
      'summary': {},
      'events': [],
    });
    final rows = toRows(s);
    expect(rows.every((r) => r.lat == null), isTrue);
    expect(derivePhases(rows).single.stopPos, isNull);
  });
}
