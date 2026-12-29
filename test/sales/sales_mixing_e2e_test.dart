// Lịch ngày, lệnh trộn, lịch trộn against a LOCAL backend (never production). Skipped unless SALES_E2E_API is set:
//   SALES_E2E_API=http://localhost:5080/api/v1/ SALES_E2E_PASSWORD=... [SALES_E2E_W=320 SALES_E2E_SCALE=1.3] \
//   [SALES_E2E_SHOTS=/tmp/shots] flutter test test/sales/sales_mixing_e2e_test.dart [--update-goldens]
// Accounts kd.test / sx.test / vh.test / ql.test come from nguyenanh-sales/local-dev/seed-local.js.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/core/network/api_client.dart';
import 'package:nguyenanh/features/sales/presentation/sales_home_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_mixing.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';
import 'package:nguyenanh/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _api = Platform.environment['SALES_E2E_API'];
final _password = Platform.environment['SALES_E2E_PASSWORD'] ?? '';
final _shots = Platform.environment['SALES_E2E_SHOTS'];
final _w = double.tryParse(Platform.environment['SALES_E2E_W'] ?? '') ?? 360;
final _scale = double.tryParse(Platform.environment['SALES_E2E_SCALE'] ?? '') ?? 1.0;

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/home/tho/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf']) {
    roboto.addFont(Future.value(ByteData.view(File('$dir/$f').readAsBytesSync().buffer)));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(File('$dir/MaterialIcons-Regular.otf').readAsBytesSync().buffer)));
  await icons.load();
}

Future<String> _token(String user) async {
  final r = await Dio(BaseOptions(baseUrl: _api!)).post('/auth/login', data: {'username': user, 'password': _password});
  final d = r.data is Map && r.data['data'] is Map ? r.data['data'] : r.data;
  return d['accessToken'].toString();
}

Future<void> _login(String user) async {
  final r = await Dio(BaseOptions(baseUrl: _api!)).post('/auth/login', data: {'username': user, 'password': _password});
  final d = r.data is Map && r.data['data'] is Map ? r.data['data'] : r.data;
  SharedPreferences.setMockInitialValues({'access_token': d['accessToken'].toString(), 'user_role': d['role'].toString()});
  ApiClient.dio = Dio(BaseOptions(baseUrl: _api!, headers: {'Content-Type': 'application/json'}))
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          final p = await SharedPreferences.getInstance();
          o.headers['Authorization'] = 'Bearer ${p.getString('access_token')}';
          h.next(o);
        },
      ),
    );
}

/// Raw API call as [user] (test data setup).
Future<Map<String, dynamic>> _call(String user, String method, String path, [Map<String, dynamic>? body]) async {
  final dio = Dio(BaseOptions(baseUrl: _api!, headers: {'Authorization': 'Bearer ${await _token(user)}'}));
  final r = await dio.request(
    path,
    data: body,
    options: Options(method: method),
  );
  return Map<String, dynamic>.from(r.data['data'] as Map);
}

Widget _app(Widget home) => ScreenUtilInit(
  designSize: const Size(393, 852),
  builder: (_, _) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto', colorSchemeSeed: const Color(0xFF2563EB)),
    locale: const Locale('vi'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    navigatorKey: ApiClient.navigatorKey,
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(_scale)),
      child: child!,
    ),
    home: home,
  ),
);

Future<void> _settle(WidgetTester t, {Finder? until}) async {
  for (var i = 0; i < 40; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump(const Duration(milliseconds: 100));
    final spinning = find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    if (!spinning && (until == null ? i >= 3 : until.evaluate().isNotEmpty)) break;
  }
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _shot(WidgetTester t, String name) async {
  if (_shots == null) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(Uri.file('$_shots/$name${_w == 360 && _scale == 1 ? '' : '-w${_w.toInt()}'}.png')),
  );
}

/// Lets in-flight HTTP calls end, unmounts (cancels the poll timers) and flushes idle timers.
Future<void> _finish(WidgetTester t) async {
  await _settle(t);
  await t.pumpWidget(const SizedBox());
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
  await t.pump(const Duration(seconds: 5));
}

Finder _list<T>() => find.descendant(of: find.byType(T), matching: find.byType(Scrollable)).first;

Future<void> _nextDay(WidgetTester t) async {
  await t.tap(find.byTooltip('Ngày sau').first);
  await _settle(t);
}

void main() {
  final skip = _api == null ? 'SALES_E2E_API not set (local backend only)' : null;
  late String code;
  late String customer;

  setUpAll(() async {
    HttpOverrides.global = null;
    if (skip != null) return;
    await _loadFonts();
    // A fresh order for tomorrow: confirmed, QLCL note, mixing order issued at Trạm A
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final day = '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
    final meta = await _call('kd.test', 'GET', '/sales/meta');
    final stationA = (meta['stations'] as List).firstWhere((s) => s['station_name'] == 'Trạm A')['station_id'];
    customer = 'Cty Đức Sơn app ${DateTime.now().millisecondsSinceEpoch % 100000}';
    var o = await _call('kd.test', 'POST', '/sales/orders', {
      'new_customer': {'customer_name': customer},
      'new_site': {'site_name': 'Trường MN Kitty, Đồng Phú'},
      'pour_date': day,
      'proposed_time': '07:00',
      'approve_now': true,
      'concrete_grade': 'M250',
      'strength_age': 'R28',
      'slump': '12±2',
      'pour_item': 'Móng vỉa',
      'est_volume': 5,
      'pump_option': 'Xả',
      'casting_sample': true,
      'note': '0949536246',
    });
    code = o['order_code'] as String;
    o = await _call('ql.test', 'PUT', '/sales/orders/${o['sales_order_id']}/qc', {
      'qc_note': 'PG 0.8, sụt cận trên',
      'version': o['version'],
    });
    o = await _call('kd.test', 'POST', '/sales/orders/${o['sales_order_id']}/confirm', {'confirmed_volume': 5, 'version': o['version']});
    await _call('sx.test', 'POST', '/sales/orders/${o['sales_order_id']}/mix-issue', {'version': o['version'], 'station_id': stationA});
  });

  testWidgets('kd: Lịch ngày theo mẫu, sửa một ô', (t) async {
    t.view.physicalSize = Size(_w * 2, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(() => _login('kd.test'));
    final perms = await t.runAsync(() => SalesPerms.load());
    expect(perms!.viewDaySheet, isTrue);
    await t.pumpWidget(_app(SalesHomePage(perms: perms)));
    await _settle(t);
    await t.tap(find.text('Lịch đổ'));
    await _settle(t);
    await _nextDay(t);
    await _settle(t, until: find.textContaining('ÂM LỊCH'));
    expect(find.textContaining('ÂM LỊCH'), findsOneWidget);
    await _shot(t, 'day-sheet');
    expect(find.textContaining('lỗi dữ liệu'), findsNothing); // CĐT: không cần báo lỗi dữ liệu
    expect(find.text('KL chốt'), findsOneWidget); // cột KL chốt bật / tắt riêng
    await t.scrollUntilVisible(find.text('TỔNG'), 300, scrollable: _list<SalesDaySheetTab>());
    await t.pumpAndSettle();
    expect(find.text('TỔNG'), findsOneWidget);
    await _shot(t, 'day-sheet-total');
    await t.scrollUntilVisible(find.text('Cột ẩn'), -300, scrollable: _list<SalesDaySheetTab>());
    await t.pumpAndSettle();

    // hidden columns
    await t.tap(find.text('Cột ẩn'));
    await t.pump(const Duration(milliseconds: 300));
    await _shot(t, 'day-sheet-hidden');

    // open the new order's row → edit "Ghi chú"
    final row = find.text(customer);
    await t.scrollUntilVisible(row, 300, scrollable: _list<SalesDaySheetTab>());
    await t.pumpAndSettle();
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.text('Mở chi tiết đơn'), findsOneWidget);
    await _shot(t, 'day-sheet-row');
    // kinh doanh ghi được cột cấp phối theo yêu cầu của khách
    final qcTile = find.widgetWithText(ListTile, 'Cấp phối');
    await t.scrollUntilVisible(qcTile, 200, scrollable: find.byType(Scrollable).last);
    expect(find.descendant(of: qcTile, matching: find.byIcon(Icons.edit_outlined)), findsOneWidget);
    final noteTile = find.widgetWithText(ListTile, 'Ghi chú');
    await t.scrollUntilVisible(noteTile, 200, scrollable: find.byType(Scrollable).last);
    await t.tap(noteTile);
    await t.pumpAndSettle();
    expect(find.text('Lý do sửa'), findsOneWidget); // đơn đã chốt
    await t.enterText(find.widgetWithText(TextField, 'Ghi chú'), '0949536246 · gọi trước 30 phút');
    await t.enterText(find.widgetWithText(TextField, 'Lý do sửa'), 'Khách dặn thêm');
    await _shot(t, 'day-sheet-edit');
    await t.tap(find.text('Lưu'));
    await _settle(t, until: find.text('Đã lưu'));
    if (find.text('Đã lưu').evaluate().isEmpty) {
      // ignore: avoid_print
      print(find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().join(' | '));
    }
    expect(find.text('Đã lưu'), findsOneWidget);
    await _finish(t);
  });

  testWidgets('trạm trộn: hoàn thành lệnh', (t) async {
    t.view.physicalSize = Size(_w * 2, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(() => _login('vh.test'));
    final perms = await t.runAsync(() => SalesPerms.load());
    expect(perms!.viewMixing, isTrue);
    expect(perms.viewSchedule, isFalse);
    await t.pumpWidget(_app(SalesHomePage(perms: perms)));
    await _settle(t);
    await _nextDay(t);
    await _settle(t, until: find.byType(FilledButton));
    await _shot(t, 'mixing');
    final card = find.text(code);
    await t.scrollUntilVisible(card, 300, scrollable: _list<SalesMixingTab>());
    await t.pumpAndSettle();
    expect(card, findsOneWidget);
    // the card's own "Hoàn thành" button
    final done = find.descendant(
      of: find.ancestor(of: card, matching: find.byType(InkWell)).at(1), // outer card (the first one is the code chip)
      matching: find.widgetWithText(FilledButton, 'Hoàn thành'),
    );
    await t.scrollUntilVisible(done, 100, scrollable: _list<SalesMixingTab>());
    await t.pumpAndSettle();
    await t.tap(done.hitTestable());
    await t.pumpAndSettle();
    expect(find.textContaining('Hoàn thành '), findsOneWidget); // hộp xác nhận
    await t.tap(find.widgetWithText(FilledButton, 'Hoàn thành').last);
    await _settle(t, until: find.text('Đã hoàn thành'));
    expect(find.text('Đã hoàn thành'), findsOneWidget);
    await _finish(t);
  });

  testWidgets('sản xuất: chọn trạm phát lệnh, người trực trạm', (t) async {
    t.view.physicalSize = Size(_w * 2, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(() => _login('sx.test'));
    final perms = await t.runAsync(() => SalesPerms.load());
    expect(perms!.issue, isTrue);
    await t.pumpWidget(_app(SalesHomePage(perms: perms)));
    await _settle(t);
    await t.tap(find.text('Sản xuất'));
    await _settle(t);
    await _nextDay(t);
    await _settle(t, until: find.textContaining('Chờ phát'));
    expect(find.textContaining('Chờ phát'), findsOneWidget);
    await _shot(t, 'production');
    await t.tap(find.byTooltip('Người trực trạm'));
    await _settle(t, until: find.text('Người trực trạm'));
    expect(find.text('Trạm A'), findsWidgets);
    await _shot(t, 'operators');
    await _finish(t);
  });
}
