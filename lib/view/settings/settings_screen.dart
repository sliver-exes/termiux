import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:termiux/app/licenses.dart';
import 'package:termiux/core/diagnostics.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';
import 'package:termiux/view/settings/backup_sync_page.dart';
import 'package:termiux/view/settings/security_settings_section.dart';
import 'package:termiux/view/settings/settings_widgets.dart';
import 'package:termiux/view/settings/terminal_settings_section.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Settings: a flat list in the Termius layout. The Account block leads to
/// backup and sync, appearance and security; the Terminal block holds the
/// terminal options.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static void _open(BuildContext context, String title, Widget child) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsSubPage(title: title, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PageFrame(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              8,
              AppSpace.screen,
              16,
            ),
            children: [
              SettingsGroup(
                title: 'Account',
                children: [
                  SettingsRow(
                    key: const Key('backupSyncRow'),
                    icon: Icons.cloud_sync_rounded,
                    title: 'Backup & sync',
                    chevron: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BackupSyncPage(),
                      ),
                    ),
                  ),
                  SettingsRow(
                    key: const Key('appearanceRow'),
                    icon: Icons.palette_rounded,
                    title: 'Appearance',
                    chevron: true,
                    onTap: () => _open(
                      context,
                      'Appearance',
                      const AppearanceSettingsSection(),
                    ),
                  ),
                  SettingsRow(
                    key: const Key('securityRow'),
                    icon: Icons.lock_rounded,
                    title: 'Security',
                    summary:
                        'App lock, how long it waits before asking again, and '
                        'hiding the app in the recent apps list.',
                    chevron: true,
                    onTap: () => _open(
                      context,
                      'Security',
                      const SecuritySettingsSection(),
                    ),
                  ),
                ],
              ),
              const TerminalSettingsRows(),
              const SettingsGroup(
                title: 'General',
                children: [_ConfirmDeleteRow(), _AboutRow(), _DiagnosticsRow()],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow();

  @override
  Widget build(BuildContext context) {
    return SettingsRow(
      key: const Key('aboutLicences'),
      icon: Icons.info_rounded,
      title: 'About & licences',
      summary: '$kAppName $kAppVersion',
      onTap: () => showLicensePage(
        context: context,
        applicationName: kAppName,
        applicationVersion: kAppVersion,
      ),
    );
  }
}

/// Copies version and platform facts for a bug report.
class _DiagnosticsRow extends StatelessWidget {
  const _DiagnosticsRow();

  @override
  Widget build(BuildContext context) {
    return SettingsRow(
      key: const Key('copyDiagnostics'),
      icon: Icons.content_copy_rounded,
      title: 'Copy diagnostics',
      summary: 'App version and platform, no hosts or secrets.',
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        await Clipboard.setData(ClipboardData(text: buildDiagnostics()));
        messenger.showSnackBar(
          const SnackBar(content: Text('Diagnostics copied')),
        );
      },
    );
  }
}

/// Hosts and snippets can be deleted without a dialog because the snackbar
/// offers Undo; this turns the dialog back on. Keys always confirm.
class _ConfirmDeleteRow extends StatelessWidget {
  const _ConfirmDeleteRow();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppPreferences.instance,
      builder: (context, _) => SettingsSwitchRow(
        key: const Key('confirmDeleteSwitch'),
        icon: Icons.delete_sweep_rounded,
        title: 'Confirm before deleting',
        summary: 'Hosts and snippets. Keys always ask.',
        value: AppPreferences.instance.confirmDelete,
        onChanged: AppPreferences.instance.setConfirmDelete,
      ),
    );
  }
}
