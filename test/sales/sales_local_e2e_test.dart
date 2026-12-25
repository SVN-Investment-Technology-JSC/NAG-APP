// End-to-end check of the "Kinh doanh" screens against a LOCAL backend (never production).
// Skipped unless SALES_E2E_API is set, e.g.:
//   SALES_E2E_API=http://localhost:5080/api/v1/ SALES_E2E_PASSWORD=... SALES_E2E_SHOTS=/tmp/shots \
//     flutter test test/sales/sales_local_e2e_test.dart --update-goldens
// Accounts kd.test / tt.test / sx.test come from the local seed (nguyenanh-sales/local-dev/seed-local.js).
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/core/network/api_client.dart';
import 'package:nguyenanh/features/sales/presentation/sales_home_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_detail_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';
import 'package:nguyenanh/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _api = Platform.environment['SALES_E2E_API'];
final _password = Platform.environment['SALES_E2E_PASSWORD'] ?? '';
final _shots = Platform.environment['SALES_E2E_SHOTS'];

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

Future<void> _login(String user) async {
  final r = await Dio(BaseOptions(baseUrl: _api!)).post('/auth/login', data: {'username': user, 'password': _password});
  final d = r.data is Map && r.data['data'] is Map ? r.data['data'] : r.data;
  SharedPreferences.setMockInitialValues({
    'access_token': d['accessToken'].toString(),
    'user_role': d['role'].toString(),
  });
  ApiClient.dio = Dio(BaseOptions(baseUrl: _api!, headers: {'Content-Type': 'application/json'}))
    ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
      final p = await SharedPreferences.getInstance();
      o.headers['Authorization'] = 'Bearer ${p.getString('access_token')}';
      h.next(o);
    }));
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
        home: home,
      ),
    );

/// Lets real network calls finish, then rebuilds; until [until] finds something (or ~12 s).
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
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$_shots/$name.png')));
}

void main() {
  final skip = _api == null ? 'SALES_E2E_API not set (local backend only)' : null;

  setUpAll(() async {
    HttpOverrides.global = null; // real HTTP to the local backend
    if (skip == null) await _loadFonts();
  });

  testWidgets('tt nhận lịch → kd duyệt + chốt → sx tiếp nhận (local)', (t) async {
    t.view.physicalSize = const Size(720, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final customer = 'KH thử app ${DateTime.now().millisecondsSinceEpoch % 100000}';

    // ── thị trường: nhận lịch với khách mới ──
    await t.runAsync(() => _login('tt.test'));
    final ttPerms = await t.runAsync(() => SalesPerms.load());
    expect(ttPerms!.create, isTrue);
    expect(ttPerms.approve, isFalse);
    expect(ttPerms.viewProduction, isFalse);
    await t.pumpWidget(_app(SalesHomePage(perms: ttPerms)));
    await _settle(t, until: find.text('Nhận lịch'));
    expect(find.text('Sản xuất'), findsNothing); // no production tab for thị trường
    await _shot(t, '01-tt-lich-do');

    await t.tap(find.widgetWithText(FloatingActionButton, 'Nhận lịch'));
    await _settle(t, until: find.text('Khách mới'));
    await t.tap(find.text('Khách mới'));
    await t.pump();
    await t.enterText(find.widgetWithText(TextField, 'Tên khách'), customer);
    await t.enterText(find.widgetWithText(TextField, 'SĐT'), '09${DateTime.now().millisecondsSinceEpoch % 100000000}');
    await t.enterText(find.widgetWithText(TextField, 'Tên công trình'), 'Nhà ở Đồng Hới');
    await t.enterText(find.widgetWithText(TextField, 'Mác'), 'M300');
    await t.enterText(find.widgetWithText(TextField, 'KL dự kiến (m³)'), '24');
    // giờ đề xuất 07:00
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Chọn giờ'));
    await t.pumpAndSettle();
    await t.tap(find.text('Chọn giờ'));
    await t.pumpAndSettle();
    await _shot(t, '02a-time-picker');
    await t.tap(find.byWidgetPredicate((w) => w is ButtonStyleButton && w.child is Text && (w.child as Text).data!.toUpperCase() == 'OK').last);
    await t.pumpAndSettle();
    await _shot(t, '02-tt-form');
    await t.scrollUntilVisible(find.text('NV thị trường'), 300, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await _shot(t, '02b-tt-form-cuoi');
    await t.tap(find.widgetWithText(FilledButton, 'Nhận lịch'));
    await _settle(t, until: find.text('Kinh doanh'));
    await _settle(t, until: find.text(customer));
    expect(find.text(customer), findsWidgets);
    await _shot(t, '03-tt-sau-nhan-lich');
    await t.pumpWidget(const SizedBox());

    // order id by the customer name (API)
    final id = await t.runAsync(() async {
      final r = await ApiClient.dio.get('/sales/orders', queryParameters: {
        'from': ymd(DateTime.now()),
        'to': ymd(DateTime.now().add(const Duration(days: 3))),
        'q': customer,
      });
      final items = (r.data['data']['items'] as List);
      return (items.first as Map)['sales_order_id'] as int;
    });
    expect(id, isNotNull);

    // ── kinh doanh: duyệt giờ rồi chốt khối lượng ──
    await t.runAsync(() => _login('kd.test'));
    final kdPerms = (await t.runAsync(() => SalesPerms.load()))!;
    await t.pumpWidget(_app(SalesOrderDetailPage(orderId: id!, perms: kdPerms)));
    await _settle(t, until: find.text('Duyệt giờ'));
    await _shot(t, '04-kd-chi-tiet-cho-duyet');
    await t.tap(find.widgetWithText(FilledButton, 'Duyệt giờ'));
    await t.pumpAndSettle();
    await _shot(t, '05-kd-duyet-gio');
    await t.tap(find.widgetWithText(FilledButton, 'Duyệt'));
    await _settle(t, until: find.text('Chốt KL, gửi SX'));
    expect(find.text('Chờ chốt KL'), findsWidgets);
    await t.tap(find.widgetWithText(FilledButton, 'Chốt KL, gửi SX'));
    await t.pumpAndSettle();
    await _shot(t, '06-kd-chot-kl');
    await t.tap(find.widgetWithText(FilledButton, 'Chốt'));
    await _settle(t, until: find.text('Đã chốt, gửi SX'));
    expect(find.text('Đã chốt, gửi SX'), findsWidgets);
    await t.drag(find.byType(ListView).first, const Offset(0, -2400));
    await t.pumpAndSettle();
    await _shot(t, '07-kd-nhat-ky');
    await t.pumpWidget(const SizedBox());

    // ── sản xuất: chỉ thấy Lịch sản xuất, tiếp nhận đơn ──
    await t.runAsync(() => _login('sx.test'));
    final sxPerms = (await t.runAsync(() => SalesPerms.load()))!;
    expect(sxPerms.viewSchedule, isFalse);
    expect(sxPerms.operate, isTrue);
    await t.pumpWidget(_app(SalesHomePage(perms: sxPerms)));
    await _settle(t);
    // the order is for tomorrow
    await t.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await _settle(t, until: find.text(customer));
    expect(find.text(customer), findsOneWidget);
    await _shot(t, '08-sx-lich-san-xuat');
    final card = find.ancestor(of: find.text(customer), matching: find.byType(InkWell)).first;
    await t.tap(find.descendant(of: card, matching: find.widgetWithText(FilledButton, 'Tiếp nhận')));
    await _settle(t);
    await t.pumpWidget(const SizedBox());

    final acked = await t.runAsync(() async => (await ApiClient.dio.get('/sales/orders/$id')).data['data']['production_ack_at']);
    expect(acked, isNotNull);
    debugPrint('E2E order $id acked at $acked');
  }, skip: skip != null);
}
