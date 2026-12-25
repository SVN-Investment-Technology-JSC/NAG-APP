import 'dart:async';

import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:nguyenanh/core/update/app_update_service.dart';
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
  StreamSubscription<InstallStatus>? _install;

  AppUpdateService get _service => widget.service ?? AppUpdateService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _first = Timer(widget.firstDelay, _check);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _first?.cancel();
    _install?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && (_lastCheck == null || DateTime.now().difference(_lastCheck!) > widget.minGap)) {
      _check();
    }
  }

  Future<void> _check() async {
    if (_busy || !mounted) return;
    _busy = true;
    _lastCheck = DateTime.now();
    try {
      final offer = await _service.check();
      if (offer == null || !mounted) return;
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
      if (offer.kind == UpdateKind.store) {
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
  const AppUpdateDialog({super.key, required this.offer});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final body = offer.version != null ? l10n.updateAvailableBodyVersion(offer.version!) : l10n.updateAvailableBody;
    return AlertDialog(
      icon: const Icon(Icons.system_update_rounded, size: 36),
      title: Text(l10n.updateAvailableTitle, textAlign: TextAlign.center),
      content: SingleChildScrollView(child: Text(body, textAlign: TextAlign.center)),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowAlignment: OverflowBarAlignment.center,
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.updateLater)),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.updateNow)),
      ],
    );
  }
}
