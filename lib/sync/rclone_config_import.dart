import 'dart:io';

import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/rclone_remote.dart';
import 'package:termiux/sync/sync_models.dart';

/// Copies a user-picked `rclone.conf` into app-private storage and lists its
/// remotes.
///
/// The new file is written to a temp file that is made private (`chmod 600`)
/// before any secret goes into it, and checked there with `--config <tmp>`:
/// rclone must accept it and it must list a remote. Only then is it renamed
/// over the live config, so a running sync never sees a half-checked file and
/// a rejected import leaves the old config untouched. Crypt remotes need
/// nothing special: rclone reads them.
Future<List<String>> importRcloneConfig({
  required RcloneRunner runner,
  required String sourcePath,
}) async {
  final dest = File(runner.configPath);
  await dest.parent.create(recursive: true);
  final tmp = File('${dest.path}.tmp');
  try {
    if (await tmp.exists()) {
      await tmp.delete();
    }
    await tmp.create();
    await _private(tmp.path);
    await tmp.writeAsBytes(await File(sourcePath).readAsBytes(), flush: true);
    final remotes = await RcloneRemote(
      runner.withConfig(tmp.path),
    ).listRemotes();
    if (remotes.isEmpty) {
      throw const SyncException('That rclone.conf has no remotes.');
    }
    await tmp.rename(dest.path);
    return remotes;
  } on Object {
    try {
      if (await tmp.exists()) {
        await tmp.delete();
      }
    } on Object {
      // Overwritten by the next import.
    }
    rethrow;
  }
}

Future<void> _private(String path) async {
  if (Platform.isAndroid || Platform.isLinux || Platform.isMacOS) {
    final r = await Process.run('chmod', ['600', path]);
    if (r.exitCode != 0) {
      throw FileSystemException(
        'Could not make the rclone config private',
        path,
      );
    }
  }
}
