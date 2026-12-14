import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nguyenanh/core/update/app_update_service.dart';
import 'package:nguyenanh/core/update/app_update_watcher.dart';
import 'package:nguyenanh/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppUpdateService _ios({required String store, String current = '2.3.0', Map<String, dynamic>? raw, List<String>? urls}) => AppUpdateService(
      isIos: true,
      isAndroid: false,
      currentVersion: () async => current,
      fetchJson: (url) async {
        urls?.add(url);
        return raw ??
            {
              'resultCount': 1,
              'results': [
                {'version': store, 'trackViewUrl': 'https://apps.apple.com/vn/app/id123'}
              ]
            };
      },
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('compareVersions', () {
    test('numeric, not alphabetical', () {
      expect(compareVersions('2.10.0', '2.9.9') > 0, isTrue);
      expect(compareVersions('2.3.0', '2.3.0'), 0);
      expect(compareVersions('2.3', '2.3.0'), 0);
      expect(compareVersions('2.3.0', '2.3.1') < 0, isTrue);
      expect(compareVersions('2.3.0+26', '2.3.0'), 0);                  // the build number is not part of the version
      expect(compareVersions('3.0.0-beta', '2.9.9') > 0, isTrue);
    });
  });

  group('App Store check (iPhone)', () {
    test('offers a newer store version with its link', () async {
      final o = await _ios(store: '2.4.0').check();
      expect(o?.kind, UpdateKind.store);
      expect(o?.version, '2.4.0');
      expect(o?.storeUrl, 'https://apps.apple.com/vn/app/id123');
      expect(o?.mandatory, isFalse);
    });

    test('nothing when up to date or the installed build is newer (TestFlight)', () async {
      expect(await _ios(store: '2.3.0').check(), isNull);
      expect(await _ios(store: '2.2.9').check(), isNull);
    });

    test('nothing when the app is not found, and a failed lookup never throws', () async {
      expect(await _ios(store: '', raw: {'resultCount': 0, 'results': []}).check(), isNull);
      final broken = AppUpdateService(isIos: true, isAndroid: false, currentVersion: () async => '2.3.0', fetchJson: (_) async => throw Exception('offline'));
      expect(await broken.check(), isNull);
    });

    test('asks the Vietnamese store first, then any store', () async {
      final urls = <String>[];
      await _ios(store: '2.4.0', raw: {'results': []}, urls: urls).check();
      expect(urls.length, 2);
      expect(urls.first, contains('country=vn'));
      expect(urls.last, isNot(contains('country')));
      expect(urls.first, contains(AppUpdateService.iosBundleId));
    });

    test('"later" is remembered for that version only', () async {
      final s = _ios(store: '2.4.0');
      final o = (await s.check())!;
      await s.snooze(o);
      expect(await s.check(), isNull);                                   // snoozed for 24 h
      expect((await _ios(store: '2.5.0').check())?.version, '2.5.0');    // a newer one is offered at once
    });
  });

  test('other platforms (web, desktop) never offer anything', () async {
    final s = AppUpdateService(isIos: false, isAndroid: false, currentVersion: () async => '1.0.0', fetchJson: (_) async => throw StateError('must not be called'));
    expect(await s.check(), isNull);
  });

  group('dialog', () {
    Future<void> pump(WidgetTester t, double w, double scale, Locale locale, AppUpdateOffer offer) async {
      t.view.physicalSize = Size(w, 700);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showDialog(context: c, builder: (_) => AppUpdateDialog(offer: offer)), child: const Text('open')))),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    for (final w in [320.0, 360.0, 412.0, 768.0]) {
      for (final scale in [1.0, 1.8]) {
        testWidgets('fits at ${w.toInt()} px, text x$scale, Vietnamese', (t) async {
          await pump(t, w, scale, const Locale('vi'), const AppUpdateOffer(UpdateKind.store, version: '2.4.0'));
          expect(t.takeException(), isNull);
          expect(find.text('Có phiên bản mới'), findsOneWidget);
          expect(find.textContaining('2.4.0'), findsOneWidget);
          expect(find.text('Cập nhật'), findsOneWidget);
          expect(find.text('Để sau'), findsOneWidget);
        });
      }
    }

    testWidgets('English, and the Android text without a version number', (t) async {
      await pump(t, 360, 1.0, const Locale('en'), const AppUpdateOffer(UpdateKind.playFlexible));
      expect(t.takeException(), isNull);
      expect(find.text('New version available'), findsOneWidget);
      expect(find.textContaining('A new version of the app'), findsOneWidget);
    });

    testWidgets('"Cập nhật" answers true, "Để sau" answers false', (t) async {
      bool? answer;
      t.view.physicalSize = const Size(390, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () async => answer = await showDialog<bool>(context: c, builder: (_) => const AppUpdateDialog(offer: AppUpdateOffer(UpdateKind.store, version: '2.4.0'))), child: const Text('open')))),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.text('Để sau'));
      await t.pumpAndSettle();
      expect(answer, isFalse);
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cập nhật'));
      await t.pumpAndSettle();
      expect(answer, isTrue);
    });
  });
}
