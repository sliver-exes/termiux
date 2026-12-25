import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Result of a finished rclone run.
class RcloneResult {
  const RcloneResult(this.exitCode, this.stdout, this.stderr);
  final int exitCode;
  final String stdout;
  final String stderr;
  bool get ok => exitCode == 0;
}

/// Finds the rclone executable, or returns null when there is none.
typedef RcloneBinaryLocator = Future<String?> Function();

// Android only. The channel exists in MainActivity.kt; on Linux nothing
// registers it, and nothing calls it.
const MethodChannel _nativeChannel = MethodChannel('termiux/native');

Future<String> androidNativeLibraryDir() async {
  final dir = await _nativeChannel.invokeMethod<String>('nativeLibraryDir');
  if (dir == null) {
    throw StateError('nativeLibraryDir returned null');
  }
  return dir;
}

/// Android: `<nativeLibraryDir>/librclone.so`. CI ships the binary as
/// `jniLibs/arm64-v8a/librclone.so`; Android only lets an app exec files from
/// its nativeLibraryDir, and only extracted ones (`useLegacyPackaging = true`
/// in build.gradle.kts).
RcloneBinaryLocator androidRcloneLocator([
  Future<String> Function()? nativeLibraryDir,
]) {
  final dir = nativeLibraryDir ?? androidNativeLibraryDir;
  return () async {
    final path = p.join(await dir(), 'librclone.so');
    return await File(path).exists() ? path : null;
  };
}

/// Linux: a binary bundled next to the executable (`rclone`, `bin/rclone`,
/// `lib/rclone`), else `rclone` from PATH.
RcloneBinaryLocator linuxRcloneLocator({String? exeDir, String? pathEnv}) {
  return () async {
    final base = exeDir ?? p.dirname(Platform.resolvedExecutable);
    for (final candidate in [
      p.join(base, 'rclone'),
      p.join(base, 'bin', 'rclone'),
      p.join(base, 'lib', 'rclone'),
    ]) {
      if (await File(candidate).exists()) {
        return candidate;
      }
    }
    final path = pathEnv ?? Platform.environment['PATH'] ?? '';
    for (final dir in path.split(':')) {
      if (dir.isEmpty) {
        continue;
      }
      final candidate = p.join(dir, 'rclone');
      if (await File(candidate).exists()) {
        return candidate;
      }
    }
    return null;
  };
}

RcloneBinaryLocator defaultRcloneLocator() =>
    Platform.isAndroid ? androidRcloneLocator() : linuxRcloneLocator();

/// Runs rclone. Every call is `<rclone> --config <conf> <args>`. The config is
/// app-private and may hold credentials: never log it.
class RcloneRunner {
  RcloneRunner({required this.configPath, RcloneBinaryLocator? locator})
    : _locate = locator ?? defaultRcloneLocator();

  /// App-private `rclone.conf`.
  final String configPath;
  final RcloneBinaryLocator _locate;

  /// The same rclone, run against another config file (to check a new one
  /// before it replaces the live one).
  RcloneRunner withConfig(String path) =>
      RcloneRunner(configPath: path, locator: _locate);

  /// Path of the rclone binary, or null if this build/machine has none.
  Future<String?> binaryPath() => _locate();

  Future<bool> isAvailable() async => await binaryPath() != null;

  /// Runs `rclone <args>` to completion. When [timeout] passes the process is
  /// killed and the exit code is -1.
  Future<RcloneResult> run(List<String> args, {Duration? timeout}) async {
    final process = await start(args);
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr.transform(utf8.decoder).join();
    final code = timeout == null
        ? await process.exitCode
        : await process.exitCode.timeout(
            timeout,
            onTimeout: () {
              process.kill();
              return -1;
            },
          );
    return RcloneResult(code, await out, await err);
  }

  /// Starts rclone and hands back the process for streaming output
  /// (progress, `rcd`, `serve`). The caller owns it.
  Future<Process> start(List<String> args) async {
    final path = await binaryPath();
    if (path == null) {
      throw const FileSystemException('rclone binary is not available');
    }
    final process = await Process.start(path, [
      '--config',
      configPath,
      // Never wait for a config password or a dead connection.
      '--ask-password=false',
      '--contimeout=15s',
      '--timeout=60s',
      ...args,
    ]);
    unawaited(process.stdin.close().catchError((Object _) {}));
    return process;
  }
}
