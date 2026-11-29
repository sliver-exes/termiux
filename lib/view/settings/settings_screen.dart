import 'package:flutter/material.dart';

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
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: PageFrame(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: const [
              AppearanceSettingsSection(),
              SizedBox(height: 8),
              TerminalSettingsSection(),
              SizedBox(height: 16),
              SecuritySettingsSection(),
              SyncSettingsSection(),
              BackupSettingsSection(),
            ],
          ),
        ),
      ),
    );
  }
}
