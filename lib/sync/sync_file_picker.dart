import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// The file dialogs sync needs, behind an interface so widget tests can fake
/// them. Paths are local, readable files.
abstract interface class SyncFilePicker {
  /// Pick an `rclone.conf` (any file name).
  Future<String?> pickRcloneConf();

  /// Pick a `.tvault` backup.
  Future<String?> pickBackup();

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
  Future<bool> saveBackup(String fileName, Uint8List bytes) async {
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      dialogTitle: 'Save Termiux backup',
    );
    return saved != null;
  }
}
