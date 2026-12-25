import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import 'package:termiux/rclone/rclone_runner.dart';

/// A [RcloneRunner] that understands just the commands sync uses, backed by a
/// directory standing in for the remote `fake:`. Tests only.
class FakeRclone implements RcloneRunner {
  FakeRclone(this.root, {this.configPath = '/unused/rclone.conf'});

  /// Directory that plays the remote `fake:`.
  final Directory root;
  @override
  final String configPath;

  /// Every command line run, in order.
  final List<List<String>> log = [];

  /// When set, a `copy` stops after this many files with exit 1 (an
  /// interrupted upload). Reset to null after it fires once.
  int? failCopyAfterFiles;

  /// When true every command fails (offline).
  bool offline = false;

  @override
  RcloneRunner withConfig(String path) => FakeRclone(root, configPath: path);

  @override
  Future<String?> binaryPath() async => '/fake/rclone';
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<Process> start(List<String> args) =>
      throw UnsupportedError('FakeRclone.start');

  String _path(String arg) =>
      arg.startsWith('fake:') ? p.join(root.path, arg.substring(5)) : arg;

  @override
  Future<RcloneResult> run(List<String> args, {Duration? timeout}) async {
    log.add(args);
    if (offline) {
      return const RcloneResult(1, '', 'network unreachable');
    }
    final cmd = args.first;
    final pos = <String>[];
    String? filesFrom;
    int? count;
    int? maxSize;
    for (var i = 1; i < args.length; i++) {
      if (args[i] == '--files-from') {
        filesFrom = args[++i];
      } else if (args[i] == '--count') {
        count = int.parse(args[++i]);
      } else if (args[i] == '--max-size') {
        maxSize = _parseSize(args[++i]);
      } else if (!args[i].startsWith('--')) {
        pos.add(args[i]);
      }
    }
    switch (cmd) {
      case 'listremotes':
        return const RcloneResult(0, 'fake:\n', '');
      case 'lsjson':
        final dir = Directory(_path(pos[0]));
        if (!dir.existsSync()) {
          return const RcloneResult(3, '', 'directory not found');
        }
        final dirsOnly = args.contains('--dirs-only');
        final out = <Map<String, Object?>>[];
        for (final e in dir.listSync()) {
          final isDir = e is Directory;
          if (isDir != dirsOnly) {
            continue;
          }
          final st = e.statSync();
          out.add({
            'Path': p.basename(e.path),
            'Name': p.basename(e.path),
            'Size': isDir ? -1 : st.size,
            // Opaque, but changes on every rewrite even on a coarse clock.
            'ModTime':
                '${st.modified.toUtc().toIso8601String()}#${_versions[e.path] ?? 0}',
            'IsDir': isDir,
          });
        }
        return RcloneResult(0, jsonEncode(out), '');
      case 'cat':
        final f = File(_path(pos[0]));
        if (!f.existsSync()) {
          return const RcloneResult(4, '', 'object not found');
        }
        if (count == null) {
          return RcloneResult(0, await f.readAsString(), '');
        }
        final bytes = await f.readAsBytes();
        final head = bytes.sublist(0, min(count, bytes.length));
        return RcloneResult(0, utf8.decode(head, allowMalformed: true), '');
      case 'copy':
        final src = Directory(_path(pos[0]));
        final dst = _path(pos[1]);
        if (!src.existsSync()) {
          return const RcloneResult(3, '', 'directory not found');
        }
        final names = filesFrom == null
            ? [
                for (final e in src.listSync(recursive: true))
                  if (e is File) p.relative(e.path, from: src.path),
              ]
            : (await File(filesFrom).readAsLines()).where((l) => l.isNotEmpty);
        var n = 0;
        for (final name in names) {
          final from = File(p.join(src.path, name));
          if (!from.existsSync()) {
            continue;
          }
          if (maxSize != null && from.lengthSync() > maxSize) {
            continue;
          }
          if (failCopyAfterFiles != null && n >= failCopyAfterFiles!) {
            failCopyAfterFiles = null;
            return const RcloneResult(1, '', 'interrupted');
          }
          final to = File(p.join(dst, name));
          await to.parent.create(recursive: true);
          await from.copy(to.path);
          _versions[to.path] = ++_tick;
          n++;
        }
        return const RcloneResult(0, '', '');
      case 'copyto':
        final to = File(_path(pos[1]));
        await to.parent.create(recursive: true);
        await File(_path(pos[0])).copy(to.path);
        _versions[to.path] = ++_tick;
        return const RcloneResult(0, '', '');
      case 'deletefile':
        final f = File(_path(pos[0]));
        if (!f.existsSync()) {
          return const RcloneResult(4, '', 'object not found');
        }
        await f.delete();
        return const RcloneResult(0, '', '');
      case 'purge':
        final d = Directory(_path(pos[0]));
        if (!d.existsSync()) {
          return const RcloneResult(3, '', 'directory not found');
        }
        await d.delete(recursive: true);
        return const RcloneResult(0, '', '');
    }
    return RcloneResult(2, '', 'unsupported command $cmd');
  }

  /// `1M`, `64k` or a plain byte count (rclone's binary suffixes).
  static int _parseSize(String s) {
    final m = RegExp(r'^(\d+)([kKmMgG]?)$').firstMatch(s)!;
    final n = int.parse(m[1]!);
    return switch (m[2]!.toLowerCase()) {
      'k' => n << 10,
      'm' => n << 20,
      'g' => n << 30,
      _ => n,
    };
  }

  int _tick = 0;
  final Map<String, int> _versions = {};
}
