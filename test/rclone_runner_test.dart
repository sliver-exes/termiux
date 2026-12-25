import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/rclone/rclone_runner.dart';

File fakeRclone(String path) {
  final f = File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync('#!/bin/sh\necho "args:\$*"\nexit 3\n');
  Process.runSync('chmod', ['755', f.path]);
  return f;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('termiux_rclone_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('Android locator: <nativeLibraryDir>/librclone.so', () async {
    final locate = androidRcloneLocator(() async => dir.path);
    expect(await locate(), isNull);
    fakeRclone('${dir.path}/librclone.so');
    expect(await locate(), '${dir.path}/librclone.so');
  });

  test('Linux locator: bundled binary wins over PATH, else PATH', () async {
    final exe = Directory('${dir.path}/app')..createSync();
    final bin = Directory('${dir.path}/pathbin')..createSync();
    final locate = linuxRcloneLocator(
      exeDir: exe.path,
      pathEnv: '/nonexistent:${bin.path}',
    );
    expect(await locate(), isNull);
    fakeRclone('${bin.path}/rclone');
    expect(await locate(), '${bin.path}/rclone');
    fakeRclone('${exe.path}/lib/rclone');
    expect(await locate(), '${exe.path}/lib/rclone');
  });

  test('missing binary: not available, run throws', () async {
    final runner = RcloneRunner(
      configPath: '${dir.path}/rclone.conf',
      locator: () async => null,
    );
    expect(await runner.isAvailable(), isFalse);
    await expectLater(
      runner.run(['version']),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('execs the binary with --config first', () async {
    final bin = fakeRclone('${dir.path}/rclone');
    final runner = RcloneRunner(
      configPath: '${dir.path}/rclone.conf',
      locator: () async => bin.path,
    );
    expect(await runner.isAvailable(), isTrue);
    final r = await runner.run(['lsd', 'remote:']);
    expect(r.ok, isFalse);
    expect(r.exitCode, 3);
    expect(
      r.stdout.trim(),
      'args:--config ${dir.path}/rclone.conf --ask-password=false '
      '--contimeout=15s --timeout=60s lsd remote:',
    );
  });

  test('a run past its timeout is killed and reports -1', () async {
    final bin = File('${dir.path}/slow')
      ..writeAsStringSync('#!/bin/sh\nexec sleep 30\n');
    Process.runSync('chmod', ['755', bin.path]);
    final runner = RcloneRunner(
      configPath: '${dir.path}/rclone.conf',
      locator: () async => bin.path,
    );
    final r = await runner.run(
      ['lsd', 'remote:'],
      timeout: const Duration(milliseconds: 300),
    );
    expect(r.exitCode, -1);
  });
}
