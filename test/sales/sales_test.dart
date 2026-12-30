import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';
import 'package:nguyenanh/features/user_manage/data/permission_catalog.dart';

void main() {
  group('lunar calendar (same results as the web utils/lunar.ts)', () {
    test('known dates', () {
      final tet2026 = solarToLunar(17, 2, 2026); // Tết Bính Ngọ
      expect([tet2026.day, tet2026.month, tet2026.year], [1, 1, 2026]);
      final d = solarToLunar(25, 12, 2026);
      expect([d.day, d.month, d.year, d.leap], [17, 11, 2026, false]);
      final tet2025 = solarToLunar(29, 1, 2025);
      expect([tet2025.day, tet2025.month, tet2025.year], [1, 1, 2025]);
    });
    test('leap month 6 of 2025', () {
      final l = solarToLunar(25, 7, 2025); // 1/6 nhuận Ất Tỵ
      expect([l.day, l.month, l.leap], [1, 6, true]);
    });
    test('day label', () {
      expect(dayLabel('2026-12-25'), 'T6 25/12 · 17/11 AL');
    });
  });

  group('permissions', () {
    test('admin has everything', () {
      final p = SalesPerms.fromList('admin', const []);
      expect(p.approve && p.operate && p.deleteCustomer && p.settings, isTrue);
    });
    test('keys of the web', () {
      final p = SalesPerms.fromList('kd', const ['/sales/schedule__view', '/sales/schedule__approve', '/sales/production__view']);
      expect(p.viewSchedule, isTrue);
      expect(p.approve, isTrue);
      expect(p.confirm, isFalse);
      expect(p.viewProduction, isTrue);
      expect(p.operate, isFalse);
      expect(p.viewCustomers, isFalse);
      expect(p.any, isTrue);
      expect(SalesPerms.fromList('x', const []).any, isFalse);
    });
    test('the app permission catalog lists every sales key with a label', () {
      final keys = <String>[];
      void walk(List<PermissionNode> nodes) {
        for (final n in nodes) {
          keys.addAll(n.actions);
          walk(n.children);
        }
      }
      walk(buildPermissionTree());
      const sales = [
        'view', 'view_all', 'create', 'update', 'propose_time', 'approve', 'confirm', 'confirm_late',
        'edit_confirmed', 'dispatch', 'cancel', 'settings',
      ];
      for (final a in sales) {
        expect(keys, contains('/sales/schedule__$a'));
        expect(kPermissionNames['/sales/schedule__$a'], isNotNull);
      }
      for (final k in ['/sales/production__view', '/sales/production__operate', '/sales/customers__delete', '/configuration/app-release__update']) {
        expect(keys, contains(k));
        expect(kPermissionNames[k], isNotNull);
      }
    });
  });

  test('order JSON from the API', () {
    final o = SalesOrder.fromJson({
      'sales_order_id': 7,
      'order_code': 'BT261225-01',
      'status': 'approved',
      'customer_id': 3,
      'customer_name': 'Cty A',
      'pour_date': '2026-12-26',
      'proposed_time': '07:00',
      'approved_time': '08:00',
      'deadline_state': 'due_soon',
      'confirm_deadline': '2026-12-26T01:00:00.000Z',
      'concrete_grade': 'M300',
      'est_volume': '24.5',
      'confirmed_volume': null,
      'pump_type': 'boom',
      'version': 4,
      'pump_vehicles': [
        {'vehicle_id': 1, 'role': 'pump', 'name': 'B1', 'plate': '99C-10001'}
      ],
      'mixer_vehicles': [],
      'actual': {'count': 2, 'm3': 13.5, 'trips': [{'trip_no': '1', 'm3': 7}]},
      'logs': [
        {'sales_order_log_id': 1, 'action': 'approve', 'to_status': 'approved', 'changes': [{'label': 'Giờ duyệt', 'from': null, 'to': '08:00'}], 'created_at': '2026-12-25T02:00:00Z'}
      ],
      'warnings': ['Xe bơm B1 đã có đơn khác cùng ngày'],
    });
    expect(o.id, 7);
    expect(o.volume, 24.5);
    expect(timeOf(o), '08:00');
    expect(o.pumpVehicles.single.label, 'B1 · 99C-10001');
    expect(o.actual?.m3, 13.5);
    expect(o.logs.single.changes.single.to, '08:00');
    expect(o.warnings, hasLength(1));
    expect(o.isClosed, isFalse);
  });
}
