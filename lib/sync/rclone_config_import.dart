import 'dart:io';

import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/rclone_remote.dart';
import 'package:termiux/sync/sync_models.dart';

/// Copies a user-picked `rclone.conf` into app-private storage and lists its
/// remotes. The old config is restored if the new file lists no remotes or
/// rclone rejects it. Crypt remotes need nothing special: rclone reads them.
Future<List<String>> importRcloneConfig({
  required RcloneRunner runner,
  required String sourcePath,
}) async {
  final dest = File(runner.configPath);
  final backup = await dest.exists() ? await dest.readAsBytes() : null;
  await dest.parent.create(recursive: true);
  final tmp = File('${dest.path}.tmp');
  await tmp.writeAsBytes(await File(sourcePath).readAsBytes(), flush: true);
  await _private(tmp.path);
  await tmp.rename(dest.path);
  try {
    final remotes = await RcloneRemote(runner).listRemotes();
    if (remotes.isEmpty) {
      throw const SyncException('That rclone.conf has no remotes.');
    }
    return remotes;
  } on Object {
    if (backup == null) {
      await dest.delete();
    } else {
      await dest.writeAsBytes(backup, flush: true);
    }
    rethrow;
  }
}

Future<void> _private(String path) async {
  if (Platform.isAndroid || Platform.isLinux || Platform.isMacOS) {
    await Process.run('chmod', ['600', path]);
  }
}
