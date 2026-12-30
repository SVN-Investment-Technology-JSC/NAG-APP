import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/models/fleet_models.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fuel_analysis.dart';

void main() {
  test('litres follow the calibration table, else a straight line', () {
    expect(litresAt(50, 400), 200);
    expect(litresAt(50, null), isNull);
    const curve = [
      [0.0, 0.0],
      [20.0, 40.0],
      [100.0, 400.0],
    ];
    expect(litresAt(10, 400, curve), closeTo(20, 1e-9));
    expect(litresAt(60, 400, curve), closeTo(220, 1e-9));
    expect(litresAt(0, 400, const [
      [10.0, 30.0],
      [90.0, 370.0],
    ]), closeTo(0, 1e-9));
    expect(litresAt(100, 400, const [
      [10.0, 30.0],
      [90.0, 370.0],
    ]), closeTo(412.5, 1e-9));
  });

  test('series carries the table, shaky time and reliability', () {
    final s = FleetSeries.fromJson({
      'series': {'ts': [], 'level_filtered': [], 'fuel_rate_lph': [], 'total_fuel_l': [], 'rpm': [], 'speed': [], 'lat': [], 'lon': []},
      'sources': {'can': 10},
      'summary': {},
      'events': [],
      'tank_capacity_l': 400,
      'tank_curve': [
        [0, 0],
        [100, 400],
        ['x', 1],
      ],
      'level_shaky_s': 180,
      'capabilities': {
        'signals': {},
        'fuel': {'label': 'Ước tính', 'reliability': 'low', 'note': 'Không có bộ đếm dầu', 'calibrated': true},
        'distance': {'label': ''},
        'motion': {'label': ''},
        'engine': {'label': ''},
        'suspect': [],
      },
    });
    expect(s.tankCurve, [
      [0.0, 0.0],
      [100.0, 400.0],
    ]);
    expect(s.levelShakyS, 180);
    expect(s.capabilities!.fuelReliability, 'low');
    expect(s.capabilities!.tankCalibrated, isTrue);
  });
}
