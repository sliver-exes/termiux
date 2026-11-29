import 'package:flutter/material.dart';

import 'package:termiux/core/l10n/l10n_extensions.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/security/app_lock_policy.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/core/ui/glass_card.dart';
import 'package:termiux/core/ui/glass_chrome.dart';

String appLockTimeoutLabel(AppLocalizations l10n, AppLockTimeout t) =>
    switch (t) {
      AppLockTimeout.immediately => l10n.appLockImmediately,
      AppLockTimeout.oneMinute => l10n.appLockOneMinute,
      AppLockTimeout.fiveMinutes => l10n.appLockFiveMinutes,
    };

/// Settings cards for the app lock and the recent-apps privacy switch.
class SecuritySettingsSection extends StatelessWidget {
  const SecuritySettingsSection({super.key, this.controller});

  /// Defaults to the app-wide controller.
  final AppLockController? controller;

  Future<void> _setLock(
    BuildContext context,
    AppLockController c,
    bool on,
  ) async {
    if (!on) {
      await c.disable();
      return;
    }
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final available = await c.isAuthAvailable();
    if (!available) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.appLockUnavailable)));
      return;
    }
    if (!await c.enable(l10n.appLockReason)) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.appLockFailed)));
    }
  }

  Future<void> _pickTimeout(BuildContext context, AppLockController c) async {
    final l10n = context.l10n;
    final picked = await showGlassDialog<AppLockTimeout>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.appLockTimeout),
        children: [
          for (final t in AppLockTimeout.values)
            ListTile(
              title: Text(appLockTimeoutLabel(l10n, t)),
              trailing: t == c.timeout ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop(t),
            ),
        ],
      ),
    );
    if (picked != null) {
      await c.setTimeout(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller ?? AppLockController.instance;
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(
        children: [
          GlassCard(
            child: SwitchListTile(
              key: const Key('appLockSwitch'),
              secondary: const Icon(Icons.lock_rounded),
              title: Text(l10n.appLock),
              subtitle: Text(l10n.appLockSubtitle),
              value: c.enabled,
              onChanged: (v) => _setLock(context, c, v),
            ),
          ),
          if (c.enabled) ...[
            const SizedBox(height: 8),
            GlassCard(
              child: ListTile(
                key: const Key('appLockTimeoutTile'),
                leading: const Icon(Icons.timer_outlined),
                title: Text(l10n.appLockTimeout),
                subtitle: Text(appLockTimeoutLabel(l10n, c.timeout)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickTimeout(context, c),
              ),
            ),
          ],
          const SizedBox(height: 8),
          GlassCard(
            child: SwitchListTile(
              key: const Key('hideInRecentsSwitch'),
              secondary: const Icon(Icons.visibility_off_rounded),
              title: Text(l10n.hideInRecents),
              subtitle: Text(l10n.hideInRecentsSubtitle),
              value: c.hideInRecents,
              onChanged: c.setHideInRecents,
            ),
          ),
        ],
      ),
    );
  }
}
