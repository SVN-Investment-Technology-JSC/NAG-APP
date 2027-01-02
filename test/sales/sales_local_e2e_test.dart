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
import 'package:nguyenanh/features/sales/presentation/sales_production_tab.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_detail_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';
import 'package:nguyenanh/features/sales_portal/portal_pages.dart';
import 'package:nguyenanh/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _api = Platform.environment['SALES_E2E_API'];
final _password = Platform.environment['SALES_E2E_PASSWORD'] ?? '';
final _shots = Platform.environment['SALES_E2E_SHOTS'];
// responsive pass: SALES_E2E_W=320 SALES_E2E_SCALE=1.3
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
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(_scale)), child: child!),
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

/// Scrolls the form until the field exists (lazy lists on a narrow phone), then types.
Future<void> _enter(WidgetTester t, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  await t.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
  await t.enterText(f, text);
}

Future<void> _shot(WidgetTester t, String name) async {
  if (_shots == null) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$_shots/$name${_w == 360 && _scale == 1 ? '' : '-w${_w.toInt()}'}.png')));
}

void main() {
  final skip = _api == null ? 'SALES_E2E_API not set (local backend only)' : null;

  setUpAll(() async {
    HttpOverrides.global = null; // real HTTP to the local backend
    if (skip == null) await _loadFonts();
  });

  testWidgets('tt nhận lịch → kd duyệt + chốt → sx tiếp nhận (local)', (t) async {
    t.view.physicalSize = Size(_w * 2, 1560);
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
    await _enter(t, 'Tên khách', customer);
    await _enter(t, 'SĐT', '09${DateTime.now().millisecondsSinceEpoch % 100000000}');
    await _enter(t, 'Tên công trình', 'Nhà ở Đồng Hới');
    await _enter(t, 'Mác', 'M300');
    await _enter(t, 'KL dự kiến (m³)', '24');
    await _enter(t, 'Cấu kiện', 'Sàn');
    // giờ đề xuất 07:00
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Chọn giờ'), -250, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Chọn giờ'));
    await t.pumpAndSettle();
    await _shot(t, '02a-time-picker');
    await t.tap(find.byWidgetPredicate((w) => w is ButtonStyleButton && w.child is Text && (w.child as Text).data!.toUpperCase() == 'OK').last);
    await t.pumpAndSettle();
    await _shot(t, '02-tt-form');
    await t.scrollUntilVisible(find.text('NV kinh doanh'), 300, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await _shot(t, '02b-tt-form-cuoi');
    expect(find.text('NV thị trường'), findsNothing); // thị trường: the lịch is his own, no picker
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

    // ── sản xuất (không có quyền phát lệnh): thấy đơn trong Lịch sản xuất, chưa phát lệnh ──
    await t.runAsync(() => _login('sx0.test'));
    final sxPerms = (await t.runAsync(() => SalesPerms.load()))!;
    expect(sxPerms.viewSchedule, isFalse);
    expect(sxPerms.operate, isTrue);
    await t.pumpWidget(_app(SalesHomePage(perms: sxPerms)));
    await _settle(t);
    // the order is for tomorrow
    await t.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await _settle(t); // tomorrow's list (network needs the settle loop's runAsync)
    await _settle(t);
    await t.scrollUntilVisible(
      find.text(customer),
      300,
      scrollable: find.descendant(of: find.byType(SalesProductionTab), matching: find.byType(Scrollable)).first,
    );
    await t.pumpAndSettle();
    expect(find.text(customer), findsOneWidget);
    final card = find.ancestor(of: find.text(customer), matching: find.byType(InkWell)).first;
    expect(find.descendant(of: card, matching: find.text('Chưa phát lệnh')), findsOneWidget);
    await _shot(t, '08-sx-lich-san-xuat');
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await t.pump(const Duration(seconds: 5));
    debugPrint('E2E order $id in production list');
  }, skip: skip != null);

  testWidgets('khách đăng ký trên app → KD duyệt → khách đặt đơn (local)', (t) async {
    t.view.physicalSize = Size(_w * 2, 1560);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final phone = '09${DateTime.now().millisecondsSinceEpoch % 100000000}'.padRight(10, '7').substring(0, 10);
    SharedPreferences.setMockInitialValues({});
    ApiClient.dio = Dio(BaseOptions(baseUrl: _api!, headers: {'Content-Type': 'application/json'}))
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
        final p = await SharedPreferences.getInstance();
        final tok = p.getString('access_token');
        if (tok != null) o.headers['Authorization'] = 'Bearer $tok';
        h.next(o);
      }));

    // ── khách đăng ký ──
    await t.pumpWidget(_app(PortalRegisterPage(phone: phone)));
    await t.pumpAndSettle();
    await _enter(t, 'Họ tên', 'Chị Hoa thử app');
    await _enter(t, 'Địa chỉ', 'Bảo Ninh, Đồng Hới');
    await _enter(t, 'Mật khẩu', 'Hoa@1234');
    await _enter(t, 'Nhập lại mật khẩu', 'Hoa@1234');
    await t.pumpAndSettle();
    await _shot(t, '20-khach-dang-ky');
    await t.tap(find.widgetWithText(FilledButton, 'Đăng ký'));
    await _settle(t, until: find.text('Tài khoản đang chờ duyệt'));
    expect(find.text('Tài khoản đang chờ duyệt'), findsOneWidget);
    await _shot(t, '21-khach-cho-duyet');
    final customerToken = (await t.runAsync(() => SharedPreferences.getInstance()))!.getString('access_token');
    await t.pumpWidget(const SizedBox());

    // ── KD duyệt trên app ──
    await t.runAsync(() => _login('kd.test'));
    final kd = (await t.runAsync(() => SalesPerms.load()))!;
    expect(kd.approveAccount, isTrue);
    await t.pumpWidget(_app(SalesHomePage(perms: kd)));
    await _settle(t, until: find.widgetWithText(Tab, 'Khách hàng'));
    await t.tap(find.widgetWithText(Tab, 'Khách hàng')); // (the sheet also has a "Khách hàng" column)
    await _settle(t, until: find.textContaining('Tài khoản app'));
    await t.tap(find.textContaining('Tài khoản app').first);
    await _settle(t, until: find.text('Chị Hoa thử app'));
    await _shot(t, '22-kd-tai-khoan-app');
    final card = find.ancestor(of: find.text('Chị Hoa thử app'), matching: find.byType(Column)).first;
    await t.tap(find.descendant(of: card, matching: find.widgetWithText(FilledButton, 'Duyệt')));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Duyệt').last);
    await _settle(t);
    await t.pumpWidget(const SizedBox());

    // ── khách đặt đơn ──
    SharedPreferences.setMockInitialValues({'access_token': customerToken!, 'user_role': 'customer'});
    await t.pumpWidget(_app(const PortalOrderFormPage()));
    await _settle(t, until: find.text('Gửi đơn'));
    await _enter(t, 'Tên công trình', 'Nhà chị Hoa');
    await _enter(t, 'Địa chỉ đổ', 'Bảo Ninh');
    await t.scrollUntilVisible(find.widgetWithText(ChoiceChip, 'M250'), 300, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, 'M250'));
    await t.pump();
    await t.scrollUntilVisible(find.widgetWithText(TextField, 'Khối lượng dự kiến (m³)'), 300, scrollable: find.byType(Scrollable).first);
    await _enter(t, 'Khối lượng dự kiến (m³)', '9');
    await _enter(t, 'Cấu kiện', 'Sàn mái');
    await t.pumpAndSettle();
    await _shot(t, '23-khach-dat-don');
    await t.tap(find.widgetWithText(FilledButton, 'Gửi đơn'));
    await _settle(t, until: find.textContaining('Đã gửi đơn'));
    expect(find.textContaining('Đã gửi đơn'), findsOneWidget);
    await t.pumpWidget(const SizedBox());

    // ── khách xem trang chính và chi tiết ──
    await t.pumpWidget(_app(const PortalHomePage()));
    await _settle(t, until: find.text('Đang đặt'));
    await _settle(t, until: find.textContaining('Nhà chị Hoa'));
    expect(find.textContaining('Nhà chị Hoa'), findsOneWidget);
    await _shot(t, '24-khach-trang-chinh');
    await t.tap(find.textContaining('Nhà chị Hoa'));
    await _settle(t, until: find.text('Báo khối lượng'));
    expect(find.text('Huỷ đơn'), findsOneWidget);
    await _shot(t, '25-khach-chi-tiet');
    await t.pumpWidget(const SizedBox());

    // ── KD xem báo cáo ──
    await t.runAsync(() => _login('kd.test'));
    await t.pumpWidget(_app(SalesHomePage(perms: kd)));
    await _settle(t, until: find.text('Báo cáo'));
    await t.ensureVisible(find.text('Báo cáo').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Báo cáo').first);
    await _settle(t, until: find.text('Đơn đã chốt'));
    expect(find.text('Đơn đã chốt'), findsOneWidget);
    await _shot(t, '26-kd-bao-cao');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5)); // idle HTTP keep-alive timers of the fake zone
  }, skip: _api == null);
}
