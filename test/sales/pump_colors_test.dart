import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/features/sales/presentation/sales_pump_alts.dart';

void main() {
  testWidgets('màu bơm: chọn tự do bằng mã màu', (t) async {
    t.view.physicalSize = const Size(720, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final colors = <String, String>{'B1': '#FFFF00'};
    await t.pumpWidget(ScreenUtilInit(
      designSize: const Size(393, 852),
      builder: (_, _) => MaterialApp(
        home: Scaffold(body: PumpColorsField(names: const ['B1', 'B9'], colors: colors)),
      ),
    ));
    await t.tap(find.text('B9'));
    await t.pumpAndSettle();
    // tap a swatch of the palette (row 4, 6th = #3C78D8)
    final swatch = find.byWidgetPredicate(
        (w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == const Color(0xFF3C78D8));
    expect(swatch, findsWidgets);
    await t.tap(swatch.first);
    await t.pumpAndSettle();
    expect(colors['B9'], '#3C78D8');
    // "Màu khác": sliders then Chọn
    await t.tap(find.text('B9'));
    await t.pumpAndSettle();
    await t.tap(find.text('Màu khác'));
    await t.pumpAndSettle();
    expect(find.byType(Slider), findsNWidgets(3));
    await t.tap(find.text('Chọn'));
    await t.pumpAndSettle();
    expect(colors['B9'], isNotNull);
    await t.tap(find.text('B1'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bỏ màu'));
    await t.pumpAndSettle();
    expect(colors.containsKey('B1'), isFalse);
  });
}
