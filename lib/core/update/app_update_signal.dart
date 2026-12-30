import 'package:flutter/foundation.dart';

/// "Có bản app mới" notification tapped (or received while the app is open): AppUpdateWatcher checks at once,
/// ignoring "Để sau" and the usual gap between checks. Survives a cold start (the watcher reads [take] when it starts).
class AppUpdateSignal extends ChangeNotifier {
  AppUpdateSignal._();
  static final AppUpdateSignal instance = AppUpdateSignal._();

  String? _pendingVersion;
  bool _pending = false;

  /// [version] = the version the server announced (may be null).
  void request([String? version]) {
    _pending = true;
    _pendingVersion = (version == null || version.isEmpty) ? null : version;
    notifyListeners();
  }

  /// The pending request (its announced version, or '' when none was given); null when nothing is pending.
  String? take() {
    if (!_pending) return null;
    _pending = false;
    final v = _pendingVersion ?? '';
    _pendingVersion = null;
    return v;
  }
}
