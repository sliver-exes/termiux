import 'package:flutter/material.dart';

import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_back_label.dart';
import 'package:termiux/view/settings/backup_settings_section.dart';
import 'package:termiux/view/settings/sync_settings_section.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Sync and Backup, drilled into from one "Backup & sync" row in Settings.
class BackupSyncPage extends StatelessWidget {
  const BackupSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: BBackLabel.leadingWidth(context, 'Settings'),
        leading: const BBackLabel('Settings'),
        title: const Text('Backup & sync'),
      ),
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
            children: const [SyncSettingsSection(), BackupSettingsSection()],
          ),
        ),
      ),
    );
  }
}
