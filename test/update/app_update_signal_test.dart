// "Có bản app mới" notification → AppUpdateWatcher checks at once (AppUpdateSignal).
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/core/update/app_update_service.dart';
import 'package:nguyenanh/core/update/app_update_signal.dart';
import 'package:nguyenanh/core/update/app_update_watcher.dart';
import 'package:nguyenanh/l10n/app_localizations.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Records the links the app opens instead of opening them.
class _FakeLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> canLaunch(String url) async => true;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

/// iPhone app at [current]; the App Store has [store]; the web policy may give a download link.
AppUpdateService _ios({required String current, required String store, String? policyUrl}) => AppUpdateService(
      isIos: true,
      isAndroid: false,
      currentVersion: () async => current,
      fetchPolicy: () async => {
        'ios': {'latest_version': null, 'min_version': null, 'url': policyUrl},
      },
      fetchJson: (url) async => {
        'resultCount': 1,
        'results': [
          {'version': store, 'trackViewUrl': 'https://apps.apple.com/vn/app/id6766155436'},
        ],
      },
    );

Widget _app(AppUpdateService service) => MaterialApp(
      locale: const Locale('vi'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        // the usual first check is far away: only the notification triggers a check in these tests
        body: AppUpdateWatcher(service: service, firstDelay: const Duration(hours: 1), child: const Text('app')),
      ),
    );

void main() {
  late _FakeLauncher launcher;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
    AppUpdateSignal.instance.take(); // nothing left from another test
  });

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox()); // disposes the watcher (cancels its timers)
  }

  testWidgets('báo bản mới hơn nhưng cửa hàng chưa có → mở link cập nhật', (t) async {
    await t.pumpWidget(_app(_ios(current: '2.3.2', store: '2.3.2', policyUrl: 'https://example.test/nguyenanh.apk')));
    AppUpdateSignal.instance.request('2.4.0');
    await t.pumpAndSettle();
    expect(launcher.opened, ['https://example.test/nguyenanh.apk']);
    expect(find.byType(AppUpdateDialog), findsNothing);
    await close(t);
  });

  testWidgets('báo đúng bản đang dùng → "đã là bản mới nhất"', (t) async {
    await t.pumpWidget(_app(_ios(current: '2.3.2', store: '2.3.2')));
    AppUpdateSignal.instance.request('2.3.2');
    await t.pumpAndSettle();
    expect(find.text('Ứng dụng đã là bản mới nhất'), findsOneWidget);
    expect(launcher.opened, isEmpty);
    await close(t);
  });

  testWidgets('đã bấm "Để sau" vẫn hiện hộp cập nhật khi bấm thông báo; Cập nhật mở App Store', (t) async {
    final svc = _ios(current: '2.2.2', store: '2.3.2');
    final offer = await svc.check();
    expect(offer?.kind, UpdateKind.store);
    await svc.snooze(offer!);
    expect(await svc.check(), isNull); // the normal check stays quiet for a day
    await t.pumpWidget(_app(svc));
    AppUpdateSignal.instance.request('2.3.2');
    await t.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsOneWidget);
    await t.tap(find.text('Cập nhật'));
    await t.pumpAndSettle();
    expect(launcher.opened, ['https://apps.apple.com/vn/app/id6766155436']);
    await close(t);
  });

  testWidgets('bấm thông báo lúc app đang tắt → mở app là hỏi cập nhật ngay', (t) async {
    AppUpdateSignal.instance.request('2.3.2'); // before the watcher exists (cold start)
    await t.pumpWidget(_app(_ios(current: '2.2.2', store: '2.3.2')));
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsOneWidget);
    await t.tap(find.text('Để sau'));
    await t.pumpAndSettle();
    await close(t);
  });
}
