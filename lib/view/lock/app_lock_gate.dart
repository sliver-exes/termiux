import 'package:flutter/material.dart';

import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/security/app_lock_policy.dart';
import 'package:termiux/core/ui/glass_background.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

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

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  var _locked = true; // Covered until settings say otherwise.
  var _authenticating = false;
  var _failed = false;
  DateTime? _backgroundedAt;

  AppLockController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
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
        ExcludeSemantics(excluding: _locked, child: widget.child),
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
    final scheme = Theme.of(context).colorScheme;
    return GlassBackground(
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: ready
              ? TxCard(
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_rounded, size: 56, color: scheme.primary),
                      const SizedBox(height: 16),
                      Text(
                        l10n.appLockedTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (failed) ...[
                        const SizedBox(height: 8),
                        Text(
                          l10n.appLockFailed,
                          style: TextStyle(color: context.tx.danger),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: onUnlock,
                        icon: const Icon(Icons.lock_open_rounded, size: 20),
                        label: Text(l10n.unlock),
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
