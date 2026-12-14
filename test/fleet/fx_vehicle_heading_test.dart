import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_alert_day.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_vehicle_heading.dart';

Widget _host(double width, double textScale, Widget child) => MediaQuery(
      data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(textScale)),
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: width - 100, child: child))),
        ),
      ),
    );

void main() {
  // "responsive": the heading sits in the text column of an alert row (screen minus icon / chevron / padding, here 100 px).
  for (final w in [320.0, 360.0, 412.0, 768.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('code + plate + pills never overflow at ${w.toInt()} px, text x$scale', (tester) async {
        await tester.pumpWidget(_host(
          w,
          scale,
          const FxVehicleHeading(
            code: 'X07',
            plate: '73CD-00123',
            unread: true,
            pills: [FxPill(label: 'Cần kiểm tra', tone: Colors.red), FxReviewedPill()],
          ),
        ));
        expect(tester.takeException(), isNull);
        expect(find.text('X07'), findsOneWidget);
        expect(find.text('73CD-00123'), findsOneWidget);
      });
    }
  }

  testWidgets('a very long code and plate are cut, not overflowed', (tester) async {
    await tester.pumpWidget(_host(
      320,
      1.6,
      FxVehicleHeading(code: 'XE BỒN SỐ 07 CÔNG TRƯỜNG ' * 3, plate: '73CD-00123 ' * 6, pills: const [FxPill(label: 'Cần kiểm tra', tone: Colors.red)]),
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('no plate: only the code and the pills', (tester) async {
    await tester.pumpWidget(_host(360, 1.0, const FxVehicleHeading(code: 'X07', pills: [FxPill(label: 'Cần kiểm tra', tone: Colors.red)])));
    expect(find.text('X07'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
