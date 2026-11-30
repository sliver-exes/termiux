import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/backup_codec.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/view/records/record_display.dart';
import 'package:termiux/view/settings/sync_dialogs.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

enum RestoreMode { merge, replace }

String describeCounts(BackupHeader h) {
  final parts = [
    for (final e in h.counts.entries)
      '${e.value} ${e.key}${e.value == 1 ? '' : 's'}',
    if (h.deleted > 0) '${h.deleted} deleted',
  ];
  return parts.isEmpty ? 'empty' : parts.join(', ');
}

/// Preview dialog: what is inside (from the public header, nothing is
/// decrypted yet) and how to restore it.
Future<RestoreMode?> showRestorePreview(
  BuildContext context,
  BackupHeader h,
) => showGlassDialog<RestoreMode>(
  context: context,
  builder: (context) => TxDialog(
    title: const Text('Restore backup'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Made ${formatDateTime(DateTime.fromMillisecondsSinceEpoch(h.createdAt))}',
        ),
        if (h.device.isNotEmpty) Text('On ${h.device}'),
        Text('Contains ${describeCounts(h)}'),
        Text(
          h.keyKind == 'password'
              ? 'Sealed with a backup password'
              : 'Sealed with the sync vault key',
        ),
        const SizedBox(height: 12),
        const Text(
          'Merge adds missing and deleted items; the newest version wins. '
          'Replace makes this device match the backup.',
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(
        key: const Key('restoreReplace'),
        onPressed: () => Navigator.of(context).pop(RestoreMode.replace),
        child: const Text('Replace'),
      ),
      FilledButton(
        key: const Key('restoreMerge'),
        onPressed: () => Navigator.of(context).pop(RestoreMode.merge),
        child: const Text('Merge'),
      ),
    ],
  ),
);

/// User-facing text for a restore failure: a wrong passphrase, a damaged
/// file and a backup from a newer version read differently.
String describeRestoreError(SyncException e) {
  if (e is WrongPassphraseException) {
    return 'Wrong passphrase. Try again.';
  }
  final m = e.message.toLowerCase();
  if (m.contains('unsupported backup format')) {
    return 'This backup was made by a newer version of Termiux. '
        'Update the app to restore it.';
  }
  if (m.contains('damaged')) {
    return 'This backup file is damaged and cannot be read.';
  }
  return e.message;
}

/// Preview, confirm, restore. Handles a foreign backup's passphrase and the
/// mass-delete confirmation of a replace.
Future<void> restoreFromBytes(
  BuildContext context,
  BackupService service,
  Uint8List bytes,
) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String t) => messenger.showSnackBar(SnackBar(content: Text(t)));
  final BackupHeader header;
  try {
    header = service.preview(bytes);
  } on SyncException catch (e) {
    say(describeRestoreError(e));
    return;
  }
  final mode = await showRestorePreview(context, header);
  if (mode == null || !context.mounted) return;
  if (mode == RestoreMode.replace) {
    final ok = await showConfirmDialog(
      context,
      title: 'Replace with this backup?',
      message:
          'Items not in the backup are moved to Recently deleted, and this '
          'syncs to your other devices.',
      confirmLabel: 'Replace',
    );
    if (!ok || !context.mounted) return;
  }
  String? passphrase;
  var confirmed = false;
  for (var attempt = 0; attempt < 4; attempt++) {
    try {
      final r = await service.importBackup(
        bytes,
        passphrase: passphrase,
        replace: mode == RestoreMode.replace,
        confirmedMassDelete: confirmed,
      );
      say(
        mode == RestoreMode.replace
            ? 'Restored: ${r.applied} written, ${r.deleted} deleted'
            : 'Merged ${r.applied} item(s)',
      );
      return;
    } on BackupPassphraseRequired {
      if (!context.mounted) return;
      passphrase = await showPassphraseDialog(
        context,
        title: 'Backup passphrase',
        confirmLabel: 'Restore',
      );
      if (passphrase == null) return;
    } on MassDeleteException catch (e) {
      if (!context.mounted) return;
      confirmed = await showConfirmDialog(
        context,
        title: 'Delete ${e.count} items?',
        message:
            'Replacing would delete ${e.count} items. They go to Recently '
            'deleted for 90 days.',
        confirmLabel: 'Delete ${e.count}',
      );
      if (!confirmed) return;
    } on WrongPassphraseException catch (e) {
      // Ask again for the same file instead of making the person re-pick it.
      if (!context.mounted) return;
      say(describeRestoreError(e));
      passphrase = await showPassphraseDialog(
        context,
        title: 'Backup passphrase',
        confirmLabel: 'Restore',
      );
      if (passphrase == null) return;
    } on SyncException catch (e) {
      say(describeRestoreError(e));
      return;
    }
  }
}
