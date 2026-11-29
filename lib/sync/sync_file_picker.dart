import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// The file dialogs sync needs, behind an interface so widget tests can fake
/// them. Paths are local, readable files.
abstract interface class SyncFilePicker {
  /// Pick an `rclone.conf` (any file name).
  Future<String?> pickRcloneConf();

  /// Pick a `.tvault` backup.
  Future<String?> pickBackup();

  /// Pick a folder for local backups (on Android through the system picker).
  Future<String?> pickBackupFolder();

  /// Offer [bytes] for saving as [fileName]; false when cancelled.
  Future<bool> saveBackup(String fileName, Uint8List bytes);
}

class DefaultSyncFilePicker implements SyncFilePicker {
  const DefaultSyncFilePicker();

  Future<String?> _pick(String title) async {
    final file = await FilePicker.pickFile(dialogTitle: title);
    return file?.path;
  }

  @override
  Future<String?> pickRcloneConf() => _pick('Choose rclone.conf');

  @override
  Future<String?> pickBackup() => _pick('Choose a Termiux backup');

  @override
  // Deprecated because on Android it often returns a path the app cannot
  // write; the default (app external files) is the reliable choice there.
  Future<String?> pickBackupFolder() =>
      // ignore: deprecated_member_use
      FilePicker.getDirectoryPath(dialogTitle: 'Choose backup folder');

  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async {
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      dialogTitle: 'Save Termiux backup',
    );
    return saved != null;
  }
}
