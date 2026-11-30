import 'dart:io';

import 'package:flutter/services.dart';

import 'package:termiux/sync/sync_models.dart';

/// What the "Fix" button next to a backup error does.
enum BackupFix {
  /// Switch to the default folder (Downloads/Termiux/backups on Android).
  useDefaultFolder,

  /// Open the folder choice.
  chooseFolder,

  /// Set a backup password.
  setPassword,
}

class FriendlyBackupError {
  const FriendlyBackupError(this.message, [this.fix]);
  final String message;
  final BackupFix? fix;
}

const _perm = 'Termiux cannot write to that folder.';

/// Turns any exception from a backup into a sentence a person can act on.
FriendlyBackupError friendlyBackupError(Object e, {bool android = false}) {
  if (e is SyncException) {
    final m = e.message;
    return FriendlyBackupError(
      m,
      m.contains('backup password') ? BackupFix.setPassword : null,
    );
  }
  if (e is PlatformException) {
    final m = '${e.code} ${e.message}'.toLowerCase();
    if (m.contains('permission')) {
      return const FriendlyBackupError(
        'Termiux has no permission to save to Downloads.',
        BackupFix.useDefaultFolder,
      );
    }
    return FriendlyBackupError(
      'Could not save to Downloads${e.message == null ? '' : ': ${e.message}'}.',
    );
  }
  if (e is FileSystemException) {
    final code = e.osError?.errorCode;
    final text = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    if (code == 28 || text.contains('no space')) {
      return const FriendlyBackupError('The device is out of free space.');
    }
    if (code == 1 ||
        code == 13 ||
        code == 30 ||
        text.contains('not permitted') ||
        text.contains('permission denied') ||
        text.contains('read-only')) {
      return FriendlyBackupError(
        android
            ? '$_perm Android only lets apps save to Downloads or their own '
                  'folder.'
            : _perm,
        android ? BackupFix.useDefaultFolder : BackupFix.chooseFolder,
      );
    }
    if (code == 2 || text.contains('no such file')) {
      return const FriendlyBackupError(
        'The backup folder is gone.',
        BackupFix.useDefaultFolder,
      );
    }
  }
  return FriendlyBackupError('The backup failed ($e).');
}
