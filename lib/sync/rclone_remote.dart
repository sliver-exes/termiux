import 'dart:convert';

import 'package:termiux/rclone/rclone_runner.dart';
import 'package:termiux/sync/sync_models.dart';

/// One entry of `rclone lsjson`.
class RemoteEntry {
  const RemoteEntry({
    required this.name,
    required this.size,
    required this.modTime,
    required this.isDir,
  });
  final String name;
  final int size;
  final String modTime;
  final bool isDir;

  /// Changes whenever the object is rewritten (crypt remotes have no hashes).
  String get signature => '$modTime|$size';
}

/// Typed wrappers for the few rclone commands sync needs. Every command goes
/// through [RcloneRunner.run], which adds `--config`.
class RcloneRemote {
  RcloneRemote(this.runner);
  final RcloneRunner runner;

  static const _notFoundCodes = {3, 4};

  // Small commands give up after this; transfers rely on rclone's own idle
  // timeout instead, since a big copy can legitimately take long.
  static const _commandTimeout = Duration(minutes: 2);

  Future<RcloneResult> _run(
    String what,
    List<String> args, {
    Duration? timeout = _commandTimeout,
  }) async {
    final RcloneResult r;
    try {
      r = await runner.run(args, timeout: timeout);
    } on Exception catch (e) {
      throw SyncException('rclone could not run: $e');
    }
    if (timeout != null && r.exitCode == -1) {
      throw SyncException('rclone $what timed out');
    }
    return r;
  }

  SyncException _fail(String what, RcloneResult r) {
    final detail = r.stderr.trim().split('\n').where((l) => l.isNotEmpty);
    return SyncException(
      'rclone $what failed (exit ${r.exitCode})'
      '${detail.isEmpty ? '' : ': ${detail.last}'}',
    );
  }

  Future<List<String>> listRemotes() async {
    final r = await _run('listremotes', ['listremotes']);
    if (!r.ok) {
      throw _fail('listremotes', r);
    }
    return [
      for (final l in const LineSplitter().convert(r.stdout))
        if (l.trim().endsWith(':')) l.trim().substring(0, l.trim().length - 1),
    ];
  }

  /// Entries of [path], or null when the directory does not exist.
  Future<List<RemoteEntry>?> lsjson(
    String path, {
    bool dirsOnly = false,
  }) async {
    final r = await _run('lsjson', [
      'lsjson',
      path,
      dirsOnly ? '--dirs-only' : '--files-only',
      '--no-mimetype',
    ]);
    if (_notFoundCodes.contains(r.exitCode)) {
      return null;
    }
    if (!r.ok) {
      throw _fail('lsjson', r);
    }
    final list = jsonDecode(r.stdout.trim().isEmpty ? '[]' : r.stdout) as List;
    return [
      for (final e in list.cast<Map<String, Object?>>())
        RemoteEntry(
          name: e['Name']! as String,
          size: (e['Size'] as num?)?.toInt() ?? 0,
          modTime: e['ModTime'] as String? ?? '',
          isDir: e['IsDir'] as bool? ?? false,
        ),
    ];
  }

  /// Contents of a small text file, or null when it does not exist. With
  /// [head] only the first [head] bytes are read.
  Future<String?> cat(String path, {int? head}) async {
    final r = await _run('cat', [
      'cat',
      path,
      if (head != null) ...['--count', '$head'],
    ]);
    if (_notFoundCodes.contains(r.exitCode)) {
      return null;
    }
    if (!r.ok) {
      throw _fail('cat', r);
    }
    return r.stdout;
  }

  /// Copies a whole directory or just [files] (relative names, via
  /// `--files-from`, written by the caller to [filesFrom]). One process for any
  /// number of small files is much faster than one `copyto` each. With
  /// [maxSize] (an rclone size such as `1M`) larger source files are skipped.
  Future<void> copy(
    String src,
    String dst, {
    String? filesFrom,
    bool ignoreTimes = false,
    String? maxSize,
  }) async {
    final r = await _run('copy', [
      'copy',
      src,
      dst,
      if (filesFrom != null) ...['--files-from', filesFrom],
      if (ignoreTimes) '--ignore-times',
      if (maxSize != null) ...['--max-size', maxSize],
    ], timeout: null);
    if (!r.ok) {
      throw _fail('copy', r);
    }
  }

  Future<void> copyTo(String src, String dst) async {
    final r = await _run('copyto', [
      'copyto',
      src,
      dst,
      '--ignore-times',
    ], timeout: null);
    if (!r.ok) {
      throw _fail('copyto', r);
    }
  }

  Future<void> deleteFile(String path) async {
    final r = await _run('deletefile', ['deletefile', path]);
    if (!r.ok && !_notFoundCodes.contains(r.exitCode)) {
      throw _fail('deletefile', r);
    }
  }

  /// Removes a directory and everything in it.
  Future<void> purge(String path) async {
    // Some backends fail `purge` on a missing directory instead of exit 3.
    if (await lsjson(path) == null) {
      return;
    }
    final r = await _run('purge', ['purge', path]);
    if (!r.ok && !_notFoundCodes.contains(r.exitCode)) {
      throw _fail('purge', r);
    }
  }
}
