import 'dart:io';

import 'package:flutter/material.dart';

import 'package:termiux/sync/backup_errors.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_back_label.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/view/records/record_display.dart';
import 'package:termiux/view/settings/restore_flow.dart';
import 'package:termiux/view/vault/page_frame.dart';

/// Backups found locally and on the remote, newest first.
class RestoreBackupsScreen extends StatefulWidget {
  const RestoreBackupsScreen({
    super.key,
    required this.service,
    this.backLabel,
  });
  final BackupService service;

  /// Parent page title for the back control; null keeps the default arrow.
  final String? backLabel;

  @override
  State<RestoreBackupsScreen> createState() => _RestoreBackupsScreenState();
}

class _RestoreBackupsScreenState extends State<RestoreBackupsScreen> {
  late Future<List<BackupInfo>> _backups = _load();

  // The FutureBuilder attaches in the next frame; until then a failure would be
  // reported as unhandled, so mark it handled here (the builder still sees it).
  Future<List<BackupInfo>> _load() => widget.service.list()..ignore();

  // The setState callback must not return the Future it assigns.
  void _reload() {
    setState(() {
      _backups = _load();
    });
  }

  Future<void> _open(BackupInfo info) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await widget.service.read(info);
      if (!mounted) return;
      await restoreFromBytes(context, widget.service, bytes);
    } on Object catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyBackupError(e, android: Platform.isAndroid).message,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.backLabel == null
          ? AppBar(title: const Text('Restore from backup'))
          : AppBar(
              automaticallyImplyLeading: false,
              leadingWidth: BBackLabel.leadingWidth(context, widget.backLabel!),
              leading: BBackLabel(widget.backLabel!),
              title: const Text('Restore from backup'),
            ),
      body: SafeArea(
        child: PageFrame(
          maxWidth: 640,
          child: FutureBuilder<List<BackupInfo>>(
            future: _backups,
            builder: (context, snap) {
              if (snap.hasError) {
                return BEmptyState(
                  key: const Key('backupsError'),
                  icon: Icons.error_outline_rounded,
                  title: 'Could not list backups',
                  text: friendlyBackupError(
                    snap.error!,
                    android: Platform.isAndroid,
                  ).message,
                  actionLabel: 'Retry',
                  onAction: _reload,
                );
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return const BEmptyState(
                  key: Key('noBackups'),
                  icon: Icons.cloud_off_rounded,
                  title: 'No backups found',
                  text:
                      'Backups you create will show up here. Made one before a '
                      'reinstall? Copy it back and use Settings > Import file.',
                );
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpace.screen),
                  children: [
                    for (final b in list)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: context.b.line),
                          ),
                        ),
                        child: ListTile(
                          key: Key('backup_${b.source.name}_${b.name}'),
                          leading: BLeadingIcon(
                            b.source == BackupSource.cloud
                                ? Icons.cloud_rounded
                                : Icons.folder_rounded,
                          ),
                          title: Text(formatDateTime(b.created)),
                          subtitle: Text(
                            '${b.header.device.isEmpty ? 'unknown device' : b.header.device}'
                            ' - ${describeCounts(b.header)}',
                          ),
                          onTap: () => _open(b),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
