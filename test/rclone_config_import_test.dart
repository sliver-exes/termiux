import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/rclone_config_import.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/testing/fake_rclone.dart';

/// Lists no remotes for any config it is asked to check.
class _NoRemotes extends FakeRclone {
  _NoRemotes(super.root, {super.configPath});

  @override
  RcloneRunner withConfig(String path) => _NoRemotes(root, configPath: path);

  @override
  Future<RcloneResult> run(List<String> args, {Duration? timeout}) async =>
      args.first == 'listremotes'
      ? const RcloneResult(0, '', '')
      : super.run(args, timeout: timeout);
}

void main() {
  late Directory tmp;
  late File live;
  late File source;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('termiux_import_');
    live = File(p.join(tmp.path, 'rclone.conf'))..writeAsStringSync('OLD');
    source = File(p.join(tmp.path, 'picked.conf'))
      ..writeAsStringSync('[fake]\ntype = local\n');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a valid config is checked as a temp file, then swapped in', () async {
    final rclone = FakeRclone(tmp, configPath: live.path);
    final remotes = await importRcloneConfig(
      runner: rclone,
      sourcePath: source.path,
    );
    expect(remotes, ['fake']);
    expect(live.readAsStringSync(), '[fake]\ntype = local\n');
    expect(File('${live.path}.tmp').existsSync(), isFalse);
    if (!Platform.isWindows) {
      expect(live.statSync().mode & 0x1ff, 0x180); // 0600
    }
  });

  test('a config with no remotes leaves the live one untouched', () async {
    final rclone = _NoRemotes(tmp, configPath: live.path);
    await expectLater(
      importRcloneConfig(runner: rclone, sourcePath: source.path),
      throwsA(isA<SyncException>()),
    );
    expect(live.readAsStringSync(), 'OLD');
    expect(File('${live.path}.tmp').existsSync(), isFalse);
  });
}
