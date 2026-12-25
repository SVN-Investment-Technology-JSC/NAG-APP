import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How a newer version reaches the user.
enum UpdateKind {
  /// Android, Google Play: downloads in the background, the user taps "install" when it is ready.
  playFlexible,

  /// Android, Google Play, the release is marked high priority (>= 4) in Play Console: blocks the app until updated.
  playImmediate,

  /// iPhone: Apple does not let an app install itself; open the App Store page.
  store,
}

class AppUpdateOffer {
  final UpdateKind kind;

  /// Version name shown to the user (the App Store tells it; Google Play only tells a version code, so null on Android).
  final String? version;
  final String? storeUrl;
  const AppUpdateOffer(this.kind, {this.version, this.storeUrl});

  bool get mandatory => kind == UpdateKind.playImmediate;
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

/// Finds out whether a newer app version is on the store. Nothing here talks to the company's own servers:
/// Android asks Google Play, iPhone asks the public App Store lookup.
class AppUpdateService {
  AppUpdateService({
    Future<Map<String, dynamic>?> Function(String url)? fetchJson,
    Future<String> Function()? currentVersion,
    bool? isIos,
    bool? isAndroid,
  })  : _fetchJson = fetchJson ?? _dioFetch,
        _currentVersion = currentVersion ?? (() async => (await PackageInfo.fromPlatform()).version),
        _isIos = isIos ?? (!kIsWeb && Platform.isIOS),
        _isAndroid = isAndroid ?? (!kIsWeb && Platform.isAndroid);

  static final AppUpdateService instance = AppUpdateService();

  static const iosBundleId = 'com.savinapower.nguyenanhapp';
  static const snoozeHours = 24;
  static const _snoozeKey = 'app_update_snoozed_until';
  static const _snoozeForKey = 'app_update_snoozed_for';

  final Future<Map<String, dynamic>?> Function(String url) _fetchJson;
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
  Future<AppUpdateOffer?> check() async {
    try {
      final offer = _isAndroid ? await _checkPlay() : (_isIos ? await _checkAppStore() : null);
      if (offer == null) return null;
      if (!offer.mandatory && await _snoozed(offer)) return null;
      return offer;
    } catch (e) {
      debugPrint('app update check failed: $e');
      return null;
    }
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
