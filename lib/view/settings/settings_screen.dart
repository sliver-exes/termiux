import 'package:flutter/material.dart';

import 'package:termiux/app/licenses.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';
import 'package:termiux/view/settings/backup_settings_section.dart';
import 'package:termiux/view/settings/security_settings_section.dart';
import 'package:termiux/view/settings/sync_settings_section.dart';
import 'package:termiux/view/settings/terminal_settings_section.dart';
import 'package:termiux/view/vault/page_frame.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PageFrame(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.only(top: 30, bottom: 16),
            children: const [
              _Header('Appearance'),
              AppearanceSettingsSection(),
              SizedBox(height: 8),
              _Header('Terminal'),
              TerminalSettingsSection(),
              SizedBox(height: 16),
              SecuritySettingsSection(),
              SyncSettingsSection(),
              BackupSettingsSection(),
              SizedBox(height: 8),
              _AboutTile(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _AboutTile extends StatelessWidget {
  const _AboutTile();

  @override
  Widget build(BuildContext context) {
    return ListTile(
      key: const Key('aboutLicences'),
      leading: const Icon(Icons.info_outline),
      title: const Text('About & licences'),
      subtitle: const Text('$kAppName $kAppVersion'),
      onTap: () => showLicensePage(
        context: context,
        applicationName: kAppName,
        applicationVersion: kAppVersion,
      ),
    );
  }
}
