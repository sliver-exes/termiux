import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/security/app_lock_policy.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';

/// Covers the app with a lock screen on cold start and when it returns from
/// the background after the chosen timeout. The app below stays mounted, so
/// nothing is lost while locked.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.controller,
    required this.child,
    this.clock = DateTime.now,
  });

  final AppLockController controller;
  final Widget child;
  final DateTime Function() clock;

  /// True while a gate is covering the app. The gate sits above the
  /// Navigator, where no PopScope can reach it, so the app root reads this
  /// from its own back handler (see TermiuxApp) and swallows back while
  /// locked, instead of letting it pop routes hidden under the lock screen.
  static bool get isLocked => _lockedNow;
  static var _lockedNow = false;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  var _lockedValue = true; // Covered until settings say otherwise.

  bool get _locked => _lockedValue;
  set _locked(bool value) {
    _lockedValue = value;
    AppLockGate._lockedNow = value;
    // While locked, keep back going through the framework (and so the root
    // handler) even when the hidden navigator is at its root. After unlock,
    // hand the platform back what the navigators last reported, so the
    // system back-to-home animation returns at the root.
    unawaited(SystemNavigator.setFrameworkHandlesBack(value || _canHandlePop));
  }

  /// The last [NavigationNotification.canHandlePop] from the app below. Flutter
  /// 3.44 sends it to the platform only when it changes (`WidgetsApp`
  /// `_defaultOnNavigationNotification`, widgets/app.dart:1442-1453), so the
  /// forced `true` of the lock would otherwise stay until the next route change.
  /// `Navigator._handleHistoryChanged` (navigator.dart:3744-3753) builds it from
  /// canPop() or a route whose PopScope blocks the pop; `NavigatorPopHandler`
  /// (navigator_pop_handler.dart:105-133) is such a PopScope for a tab, and
  /// the nested `Navigator` re-dispatches `true` (navigator.dart:5917-5927).
  var _canHandlePop = false;

  var _authenticating = false;
  var _failed = false;
  DateTime? _backgroundedAt;

  AppLockController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _locked = true;
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_onControllerChanged);
    // After the first frame, so the lock screen can read the localizations.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_c.loaded) {
        _onControllerChanged();
      } else {
        _c.load();
      }
    });
  }

  @override
  void dispose() {
    AppLockGate._lockedNow = false;
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!_c.loaded || !mounted) {
      return;
    }
    if (!_c.enabled) {
      setState(() => _locked = false);
      return;
    }
    if (_locked) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    if (_locked && !_authenticating) {
      _unlock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authenticating) {
      return; // The system prompt itself pauses and resumes the app.
    }
    if (state == AppLifecycleState.paused) {
      _backgroundedAt ??= widget.clock();
    } else if (state == AppLifecycleState.resumed) {
      final lock = shouldLockOnResume(
        enabled: _c.enabled,
        backgroundedAt: _backgroundedAt,
        now: widget.clock(),
        timeout: _c.timeout,
      );
      _backgroundedAt = null;
      if (lock && !_locked) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) {
      return;
    }
    _authenticating = true;
    final reason = context.l10n.appLockReason;
    var ok = false;
    try {
      // No screen lock on the device any more means there is nothing to ask.
      ok = !await _c.isAuthAvailable() || await _c.authenticate(reason);
    } finally {
      _authenticating = false;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _failed = !ok;
      if (ok) {
        _locked = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: !_locked,
          child: ExcludeFocus(
            excluding: _locked,
            child: NotificationListener<NavigationNotification>(
              onNotification: (n) {
                _canHandlePop = n.canHandlePop;
                return false; // Let WidgetsApp see it too.
              },
              child: ExcludeSemantics(excluding: _locked, child: widget.child),
            ),
          ),
        ),
        if (_locked)
          Positioned.fill(
            child: _LockScreen(
              ready: _c.loaded,
              failed: _failed,
              onUnlock: _unlock,
            ),
          ),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({
    required this.ready,
    required this.failed,
    required this.onUnlock,
  });

  final bool ready;
  final bool failed;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final b = context.b;
    return ColoredBox(
      color: b.bg,
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: ready
              ? Padding(
                  padding: const EdgeInsets.all(AppSpace.s24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_rounded, size: 48, color: b.accentText),
                      const SizedBox(height: AppSpace.s18),
                      Text(
                        l10n.appLockedTitle,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      if (failed) ...[
                        const SizedBox(height: AppSpace.s8),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n.appLockFailed,
                            style: TextStyle(color: b.p.bad),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpace.s24),
                      BButton(
                        label: l10n.unlock,
                        icon: Icons.lock_open_rounded,
                        onPressed: onUnlock,
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }
}
