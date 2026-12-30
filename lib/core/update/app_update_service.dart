import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nguyenanh/core/network/app_endpoints.dart';

/// How a newer version reaches the user.
enum UpdateKind {
  /// Android, Google Play: downloads in the background, the user taps "install" when it is ready.
  playFlexible,

  /// Android, Google Play, the release is marked high priority (>= 4) in Play Console: blocks the app until updated.
  playImmediate,

  /// iPhone: Apple does not let an app install itself; open the App Store page.
  store,

  /// A link set on the web (Danh mục → Phiên bản app), e.g. an APK installed outside Google Play.
  link,

  /// The installed version is older than the minimum set on the web: the app is blocked until updated.
  forced,
}

class AppUpdateOffer {
  final UpdateKind kind;

  /// Version name shown to the user (the App Store tells it; Google Play only tells a version code, so null on Android).
  final String? version;
  final String? storeUrl;

  /// "Có gì mới" written on the web.
  final String? note;
  const AppUpdateOffer(this.kind, {this.version, this.storeUrl, this.note});

  bool get mandatory => kind == UpdateKind.playImmediate || kind == UpdateKind.forced;
}

/// Version policy of one platform, set on the web (GET /app-release).
class AppReleasePolicy {
  final String? latest;
  final String? min;
  final String? url;
  final String? note;
  const AppReleasePolicy({this.latest, this.min, this.url, this.note});

  static AppReleasePolicy? fromJson(Map<String, dynamic>? body, {required bool ios}) {
    final d = body?['data'] is Map ? Map<String, dynamic>.from(body!['data']) : body;
    final p = d?[ios ? 'ios' : 'android'];
    if (p is! Map) return null;
    String? s(dynamic v) => v == null || v.toString().trim().isEmpty ? null : v.toString().trim();
    return AppReleasePolicy(latest: s(p['latest_version']), min: s(p['min_version']), url: s(p['url']), note: s(d?['note']));
  }
}

/// Compares "2.3.0" style versions segment by segment ("+26" build numbers and "-beta" suffixes are ignored).
/// Returns < 0 when [a] is older than [b], 0 when equal, > 0 when newer.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .split(RegExp(r'[+\-]'))
      .first
      .split('.')
      .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// Finds out whether a newer app version exists:
///  1. the company's policy set on the web (GET /app-release): older than "bản tối thiểu" → blocked until updated;
///  2. the store: Android asks Google Play, iPhone asks the public App Store lookup;
///  3. no store answer but the web says a newer version exists with a link (APK outside Google Play) → offer that link.
class AppUpdateService {
  AppUpdateService({
    Future<Map<String, dynamic>?> Function(String url)? fetchJson,
    Future<Map<String, dynamic>?> Function()? fetchPolicy,
    Future<String> Function()? currentVersion,
    bool? isIos,
    bool? isAndroid,
  })  : _fetchJson = fetchJson ?? _dioFetch,
        _fetchPolicy = fetchPolicy ?? (() async => _dioFetch('${AppEndpoints.apiBaseUrl}app-release')),
        _currentVersion = currentVersion ?? (() async => (await PackageInfo.fromPlatform()).version),
        _isIos = isIos ?? (!kIsWeb && Platform.isIOS),
        _isAndroid = isAndroid ?? (!kIsWeb && Platform.isAndroid);

  static const androidStoreUrl = 'https://play.google.com/store/apps/details?id=com.nguyenanhdh.quangbinh';

  static final AppUpdateService instance = AppUpdateService();

  static const iosBundleId = 'com.savinapower.nguyenanhapp';
  static const snoozeHours = 24;
  static const _snoozeKey = 'app_update_snoozed_until';
  static const _snoozeForKey = 'app_update_snoozed_for';

  final Future<Map<String, dynamic>?> Function(String url) _fetchJson;
  final Future<Map<String, dynamic>?> Function() _fetchPolicy;
  final Future<String> Function() _currentVersion;
  final bool _isIos;
  final bool _isAndroid;

  static Future<Map<String, dynamic>?> _dioFetch(String url) async {
    final r = await Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 8)))
        .get<dynamic>(url, options: Options(responseType: ResponseType.json));
    final d = r.data;
    return d is Map<String, dynamic> ? d : null;
  }

  /// The newest version worth offering, or null (up to date, snoozed, not on the store, or the check failed: never throws).
  /// [force]: opened from the "Có bản app mới" notification, so "Để sau" does not hide it.
  Future<AppUpdateOffer?> check({bool force = false}) async {
    if (!_isAndroid && !_isIos) return null;
    AppReleasePolicy? policy;
    try {
      policy = AppReleasePolicy.fromJson(await _fetchPolicy(), ios: _isIos);
    } catch (e) {
      debugPrint('app release policy unavailable: $e');
    }
    try {
      final current = await _currentVersion();
      if (policy?.min != null && compareVersions(current, policy!.min!) < 0) {
        return AppUpdateOffer(UpdateKind.forced,
            version: policy.latest ?? policy.min, storeUrl: policy.url ?? await _storeUrl(), note: policy.note);
      }
      AppUpdateOffer? offer;
      try {
        offer = _isAndroid ? await _checkPlay() : await _checkAppStore();
      } catch (e) {
        debugPrint('store update check failed: $e'); // e.g. an APK installed outside Google Play
      }
      if (offer == null && policy?.latest != null && policy?.url != null && compareVersions(current, policy!.latest!) < 0) {
        offer = AppUpdateOffer(UpdateKind.link, version: policy.latest, storeUrl: policy.url, note: policy.note);
      }
      if (offer == null) return null;
      if (policy?.note != null && offer.note == null) {
        offer = AppUpdateOffer(offer.kind, version: offer.version, storeUrl: offer.storeUrl, note: policy!.note);
      }
      if (!force && !offer.mandatory && await _snoozed(offer)) return null;
      return offer;
    } catch (e) {
      debugPrint('app update check failed: $e');
      return null;
    }
  }

  /// Installed version ("2.3.2").
  Future<String> currentVersion() => _currentVersion();

  /// Where to get a newer version: the link set on the web, else the store page. Null when unknown.
  Future<String?> updateUrl() async {
    try {
      final policy = AppReleasePolicy.fromJson(await _fetchPolicy(), ios: _isIos);
      if (policy?.url != null) return policy!.url;
    } catch (_) {}
    return _storeUrl();
  }

  /// The store page of this app (for a forced update without a link on the web).
  Future<String?> _storeUrl() async {
    if (_isAndroid) return androidStoreUrl;
    try {
      final j = await _fetchJson('https://itunes.apple.com/lookup?bundleId=$iosBundleId&country=vn');
      final r = j?['results'];
      if (r is List && r.isNotEmpty && r.first is Map) return (r.first as Map)['trackViewUrl']?.toString();
    } catch (_) {}
    return null;
  }

  Future<AppUpdateOffer?> _checkPlay() async {
    final info = await InAppUpdate.checkForUpdate();
    if (info.updateAvailability != UpdateAvailability.updateAvailable) return null;
    if (info.updatePriority >= 4 && info.immediateUpdateAllowed) return const AppUpdateOffer(UpdateKind.playImmediate);
    if (info.flexibleUpdateAllowed) return const AppUpdateOffer(UpdateKind.playFlexible);
    return info.immediateUpdateAllowed ? const AppUpdateOffer(UpdateKind.playImmediate) : null;
  }

  Future<AppUpdateOffer?> _checkAppStore() async {
    Map<String, dynamic>? first;
    for (final q in const ['&country=vn', '']) {
      final j = await _fetchJson('https://itunes.apple.com/lookup?bundleId=$iosBundleId$q');
      final results = j?['results'];
      if (results is List && results.isNotEmpty && results.first is Map) {
        first = Map<String, dynamic>.from(results.first as Map);
        break;
      }
    }
    final store = first?['version']?.toString();
    if (first == null || store == null) return null;
    if (compareVersions(store, await _currentVersion()) <= 0) return null;
    final url = first['trackViewUrl']?.toString();
    return AppUpdateOffer(UpdateKind.store, version: store, storeUrl: url == null || url.isEmpty ? null : url);
  }

  Future<bool> _snoozed(AppUpdateOffer o) async {
    final p = await SharedPreferences.getInstance();
    final until = p.getInt(_snoozeKey) ?? 0;
    final forVersion = p.getString(_snoozeForKey);
    // "later" is for one version: a still newer one is offered again at once
    return DateTime.now().millisecondsSinceEpoch < until && forVersion == (o.version ?? o.kind.name);
  }

  Future<void> snooze(AppUpdateOffer o) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_snoozeKey, DateTime.now().add(const Duration(hours: snoozeHours)).millisecondsSinceEpoch);
    await p.setString(_snoozeForKey, o.version ?? o.kind.name);
  }
}
