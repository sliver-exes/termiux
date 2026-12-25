// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:termiux/sftp/rust_sftp_client.dart';

/// One pending download: the SFTP transfer writes to [localPath], then the
/// caller either [commit]s (publish to the final place) or [abort]s.
abstract interface class DownloadTarget {
  /// Where the transfer writes to.
  String get localPath;

  /// Moves the finished file to its final place, cleans up any temp file and
  /// returns a human readable location, e.g. "Downloads/Termiux/a.txt".
  Future<String> commit();

  /// Removes everything left behind by a failed or cancelled transfer.
  Future<void> abort();
}

/// Where SFTP downloads end up, behind an interface so tests can fake it.
abstract interface class DownloadSink {
  /// Null when the user cancelled.
  Future<DownloadTarget?> begin(String fileName);
}

/// Picks the sink of the running platform: MediaStore on Android, a folder
/// picker elsewhere.
DownloadSink platformDownloadSink() =>
    Platform.isAndroid ? MediaStoreDownloadSink() : const FolderDownloadSink();

/// Android: download into an app-private cache file, then publish it to
/// Downloads/Termiux through the `termiux/downloads` channel (MediaStore on
/// API 29+) and delete the temp file.
class MediaStoreDownloadSink implements DownloadSink {
  MediaStoreDownloadSink({
    MethodChannel? channel,
    Future<Directory> Function()? tempRoot,
  }) : _channel = channel ?? const MethodChannel('termiux/downloads'),
       _tempRoot = tempRoot ?? getTemporaryDirectory;

  final MethodChannel _channel;
  final Future<Directory> Function() _tempRoot;

  @override
  Future<DownloadTarget?> begin(String fileName) async {
    final root = await _tempRoot();
    // A unique folder per download keeps the real file name and avoids
    // clashes between parallel downloads of equal names.
    final dir = await Directory(
      p.join(root.path, 'downloads'),
    ).create(recursive: true).then((d) => d.createTemp('dl_'));
    return _MediaStoreTarget(
      _channel,
      dir,
      p.join(dir.path, fileName),
      fileName,
    );
  }
}

class _MediaStoreTarget implements DownloadTarget {
  _MediaStoreTarget(this._channel, this._dir, this.localPath, this._name);
  final MethodChannel _channel;
  final Directory _dir;
  final String _name;
  @override
  final String localPath;

  @override
  Future<String> commit() async {
    try {
      final res = await _channel.invokeMapMethod<String, String>('publish', {
        'path': localPath,
        'name': _name,
      });
      return res?['location'] ?? 'Downloads/Termiux/$_name';
    } on PlatformException catch (e) {
      throw FileSystemException(e.message ?? 'Could not save to Downloads');
    } finally {
      await abort();
    }
  }

  @override
  Future<void> abort() async {
    try {
      if (await _dir.exists()) await _dir.delete(recursive: true);
    } on Object {
      // Temp folder; the OS cache cleaner gets it eventually.
    }
  }
}

/// Desktop: ask for a folder and write the file there directly.
class FolderDownloadSink implements DownloadSink {
  const FolderDownloadSink();

  @override
  Future<DownloadTarget?> begin(String fileName) async {
    final chosen = await FilePicker.getDirectoryPath(
      dialogTitle: 'Save "$fileName" to',
    );
    if (chosen == null) return null;
    return _DirectTarget(p.join(chosen, fileName));
  }
}

class _DirectTarget implements DownloadTarget {
  _DirectTarget(this._finalPath) : localPath = '$_finalPath.termiux-part';
  final String _finalPath;

  /// The transfer writes here, so a failed or cancelled download never
  /// touches an existing file of the same name.
  @override
  final String localPath;

  @override
  Future<String> commit() async {
    await File(localPath).rename(_finalPath);
    return _finalPath;
  }

  @override
  Future<void> abort() async {
    try {
      final f = File(localPath);
      if (await f.exists()) await f.delete();
    } on Object {
      // Nothing more to do.
    }
  }
}

/// Wraps a download stream so the finished file is committed to [target]
/// before the final progress event, and aborted on error or cancel.
/// [onSaved] gets the final location; [onError] the failure (also rethrown,
/// so the transfer queue shows it).
Stream<SftpProgress> publishWhenDone(
  DownloadTarget target,
  Stream<SftpProgress> inner, {
  required bool Function() isCancelled,
  required void Function(String location) onSaved,
  void Function(Object error)? onError,
}) async* {
  var committed = false;
  try {
    SftpProgress? last;
    await for (final pr in inner) {
      if (pr.done) {
        last = pr;
      } else {
        yield pr;
      }
    }
    if (isCancelled()) return;
    final location = await target.commit();
    committed = true;
    onSaved(location);
    if (last != null) yield last;
  } on Object catch (e) {
    if (!isCancelled()) onError?.call(e);
    rethrow;
  } finally {
    if (!committed) await target.abort();
  }
}
