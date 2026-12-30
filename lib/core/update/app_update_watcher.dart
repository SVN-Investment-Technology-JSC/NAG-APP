import 'dart:async';

import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:nguyenanh/core/update/app_update_service.dart';
import 'package:nguyenanh/core/update/app_update_signal.dart';
import 'package:nguyenanh/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// Wraps the signed-in part of the app: looks for a newer store version a few seconds after it opens and every time the app
/// comes back to the foreground (at most every [minGap]), and offers it. Never blocks anything unless Google Play marks
/// the release as mandatory.
class AppUpdateWatcher extends StatefulWidget {
  final Widget child;
  final AppUpdateService? service;
  final Duration firstDelay;
  final Duration minGap;

  const AppUpdateWatcher({
    super.key,
    required this.child,
    this.service,
    this.firstDelay = const Duration(seconds: 6),
    this.minGap = const Duration(hours: 6),
  });

  @override
  State<AppUpdateWatcher> createState() => _AppUpdateWatcherState();
}

class _AppUpdateWatcherState extends State<AppUpdateWatcher> with WidgetsBindingObserver {
  Timer? _first;
  DateTime? _lastCheck;
  bool _busy = false;
  bool _forcedPending = false; // a forced update is waiting: check again every time the app comes back
  StreamSubscription<InstallStatus>? _install;

  AppUpdateService get _service => widget.service ?? AppUpdateService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppUpdateSignal.instance.addListener(_onSignal);
    // a "Có bản app mới" notification opened the app: check at once
    final pushed = AppUpdateSignal.instance.take();
    _first = pushed != null ? Timer(const Duration(seconds: 1), () => _check(pushed: pushed)) : Timer(widget.firstDelay, _check);
  }

  void _onSignal() {
    final pushed = AppUpdateSignal.instance.take();
    if (pushed != null) _check(pushed: pushed);
  }

  @override
  void dispose() {
    AppUpdateSignal.instance.removeListener(_onSignal);
    WidgetsBinding.instance.removeObserver(this);
    _first?.cancel();
    _install?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (_forcedPending || _lastCheck == null || DateTime.now().difference(_lastCheck!) > widget.minGap)) {
      _check();
    }
  }

  /// [pushed]: from the "Có bản app mới" notification (the version it announced, or ''): "Để sau" is ignored, and when the
  /// store does not offer it yet the update page opens anyway (or "đã là bản mới nhất").
  Future<void> _check({String? pushed}) async {
    if (_busy || !mounted) return;
    _busy = true;
    _lastCheck = DateTime.now();
    try {
      final offer = await _service.check(force: pushed != null);
      _forcedPending = offer?.kind == UpdateKind.forced;
      if (offer == null && pushed != null && mounted) {
        await _pushedButNotOffered(pushed);
        return;
      }
      if (offer == null || !mounted) return;
      if (offer.kind == UpdateKind.forced) {
        await _forced(offer);
        return;
      }
      if (offer.kind == UpdateKind.playImmediate) {
        await InAppUpdate.performImmediateUpdate();           // Google Play's own full-screen update, the app waits for it
        return;
      }
      final accepted = await showDialog<bool>(
        context: context,
        builder: (_) => AppUpdateDialog(offer: offer),
      );
      if (!mounted) return;
      if (accepted != true) {
        await _service.snooze(offer);
        return;
      }
      if (offer.kind == UpdateKind.store || offer.kind == UpdateKind.link) {
        final url = offer.storeUrl;
        if (url != null) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      } else {
        await _startFlexible();
      }
    } catch (e) {
      debugPrint('app update flow failed: $e');
    } finally {
      _busy = false;
    }
  }

  /// The notification announced a version the store check did not offer (Google Play still rolling it out, or an APK):
  /// older app → open the update page; already that version → say so.
  Future<void> _pushedButNotOffered(String pushed) async {
    final current = await _service.currentVersion();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    if (pushed.isNotEmpty && compareVersions(current, pushed) >= 0) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.updateUpToDate)));
      return;
    }
    final url = await _service.updateUrl();
    if (url != null) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  /// Older than the minimum version set on the web: a dialog that cannot be closed. Android first tries Google Play's
  /// own immediate update; otherwise the link (APK / store page) opens and the dialog stays until the app is updated.
  Future<void> _forced(AppUpdateOffer offer) async {
    if (Theme.of(context).platform == TargetPlatform.android) {
      try {
        final info = await InAppUpdate.checkForUpdate();
        if (info.updateAvailability == UpdateAvailability.updateAvailable && info.immediateUpdateAllowed) {
          await InAppUpdate.performImmediateUpdate();
          return;
        }
      } catch (_) {
        // not installed from Google Play: use the link
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AppUpdateDialog(
          offer: offer,
          onUpdate: () {
            final url = offer.storeUrl;
            if (url != null) launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
          },
        ),
      ),
    );
  }

  Future<void> _startFlexible() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(content: Text(l10n.updateDownloading)));
    _install?.cancel();
    _install = InAppUpdate.installUpdateListener.listen((s) {
      if (s == InstallStatus.downloaded && mounted) _offerInstall();
    });
    await InAppUpdate.startFlexibleUpdate();
  }

  void _offerInstall() {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(l10n.updateDownloaded),
      duration: const Duration(days: 1),                      // stays until the user answers
      action: SnackBarAction(label: l10n.updateInstall, onPressed: () => InAppUpdate.completeFlexibleUpdate()),
    ));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "Có phiên bản mới" with [Để sau] / [Cập nhật]. Scrolls and wraps, so it also fits a small phone with a large system font.
class AppUpdateDialog extends StatelessWidget {
  final AppUpdateOffer offer;

  /// Forced update only: called by "Cập nhật" (the dialog stays open, there is no "Để sau").
  final VoidCallback? onUpdate;
  const AppUpdateDialog({super.key, required this.offer, this.onUpdate});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final forced = offer.kind == UpdateKind.forced;
    final body = forced
        ? l10n.updateRequiredBody
        : (offer.version != null ? l10n.updateAvailableBodyVersion(offer.version!) : l10n.updateAvailableBody);
    return AlertDialog(
      icon: Icon(forced ? Icons.system_security_update_warning_rounded : Icons.system_update_rounded, size: 36),
      title: Text(forced ? l10n.updateRequiredTitle : l10n.updateAvailableTitle, textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(body, textAlign: TextAlign.center),
          if (offer.note != null) ...[
            const SizedBox(height: 10),
            Text(offer.note!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ],
        ]),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      actions: forced
          ? [FilledButton(onPressed: onUpdate, child: Text(l10n.updateNow))]
          : [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.updateLater)),
              FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.updateNow)),
            ],
    );
  }
}
