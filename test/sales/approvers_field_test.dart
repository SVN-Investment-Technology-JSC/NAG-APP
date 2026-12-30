import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

void main() {
  testWidgets('người duyệt: chọn nhiều người, bỏ hết', (t) async {
    t.view.physicalSize = const Size(720, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    List<int>? got;
    await t.pumpWidget(ScreenUtilInit(
      designSize: const Size(393, 852),
      builder: (_, _) => MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SalesUsersField(
              label: 'Người duyệt',
              emptyText: 'Theo mặc định',
              options: const [SalesUser(1, 'Trần Thị Mai'), SalesUser(2, 'Lê Quốc Bảo'), SalesUser(3, 'Nguyễn Văn Hùng')],
              value: const [],
              onChanged: (v) => got = v,
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Theo mặc định'), findsOneWidget);

    // chọn 2 người
    await t.tap(find.text('Theo mặc định'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lê Quốc Bảo'));
    await t.tap(find.text('Nguyễn Văn Hùng'));
    await t.pumpAndSettle();
    await t.tap(find.text('Xong (2)'));
    await t.pumpAndSettle();
    expect(got, [2, 3]);
    expect(find.text('Lê Quốc Bảo, Nguyễn Văn Hùng'), findsOneWidget);

    // bỏ hết → theo mặc định
    await t.tap(find.text('Lê Quốc Bảo, Nguyễn Văn Hùng'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bỏ hết'));
    await t.pumpAndSettle();
    await t.tap(find.text('Xong'));
    await t.pumpAndSettle();
    expect(got, isEmpty);
    expect(find.text('Theo mặc định'), findsOneWidget);
  });

  test('cài đặt, khách hàng: đọc / gửi người duyệt', () {
    final s = SalesSettings.fromJson({'approver_ids': [5, '7']});
    expect(s.approverIds, [5, 7]);
    expect(s.toJson()['approver_ids'], [5, 7]);
    final c = SalesCustomer.fromJson({'customer_id': 1, 'customer_name': 'A', 'approver_ids': [3]});
    expect(c.approverIds, [3]);
    final m = SalesMeta.fromJson({
      'settings': {},
      'approvers': [
        {'user_id': 3, 'user_full_name': 'Lê Quốc Bảo'},
      ],
    });
    expect(m.approvers.single.name, 'Lê Quốc Bảo');
  });
}
