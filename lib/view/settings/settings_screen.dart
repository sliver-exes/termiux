import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';
import 'package:termiux/view/settings/security_settings_section.dart';
import 'package:termiux/view/settings/backup_settings_section.dart';
import 'package:termiux/view/settings/sync_settings_section.dart';
import 'package:termiux/view/settings/terminal_settings_section.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const GlassAppBar(title: Text('Settings')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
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
      ),
    );
  }
}
