import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A backup file inside a [BackupFolder]. [ref] is a file path (dart:io
/// folders) or a content URI (MediaStore).
class BackupFile {
  const BackupFile(this.name, this.ref);
  final String name;
  final String ref;
}

/// Where the local copy of the backups lives. Android uses MediaStore
/// (scoped storage forbids dart:io writes to shared storage); everything
/// else, and the app-private folder, use plain files.
abstract interface class BackupFolder {
  /// Human readable place, e.g. "Downloads/Termiux/backups".
  String get label;

  /// Backups whose name starts with [prefix] (this app's own files only).
  Future<List<BackupFile>> list({String prefix = ''});

  /// Writes [bytes] under [name] and returns the final place.
  Future<String> write(String name, Uint8List bytes);
  Future<Uint8List> read(BackupFile file);
  Future<void> delete(BackupFile file);
}

class DirBackupFolder implements BackupFolder {
  DirBackupFolder(this.dir);
  final Directory dir;

  @override
  String get label => dir.path;

  @override
  Future<List<BackupFile>> list({String prefix = ''}) async {
    if (!dir.existsSync()) return const [];
    return [
      for (final e in dir.listSync())
        if (e is File &&
            p.basename(e.path).startsWith(prefix) &&
            !e.path.endsWith('.part'))
          BackupFile(p.basename(e.path), e.path),
    ];
  }

  @override
  Future<String> write(String name, Uint8List bytes) async {
    await dir.create(recursive: true);
    final tmp = File(p.join(dir.path, '$name.part'));
    await tmp.writeAsBytes(bytes, flush: true);
    final path = p.join(dir.path, name);
    await tmp.rename(path);
    return path;
  }

  @override
  Future<Uint8List> read(BackupFile file) => File(file.ref).readAsBytes();

  @override
  Future<void> delete(BackupFile file) => File(file.ref).delete();
}

/// Downloads/Termiux/backups through the `termiux/downloads` channel (the
/// same one SFTP downloads use). The bytes go to an app-cache file first,
/// then the native side publishes them (IS_PENDING 1 -> 0).
class MediaStoreBackupFolder implements BackupFolder {
  MediaStoreBackupFolder({
    MethodChannel? channel,
    Future<Directory> Function()? tempRoot,
  }) : _channel = channel ?? const MethodChannel('termiux/downloads'),
       _tempRoot = tempRoot ?? getTemporaryDirectory;

  static const subdir = 'backups';
  static const place = 'Downloads/Termiux/backups';

  final MethodChannel _channel;
  final Future<Directory> Function() _tempRoot;

  @override
  String get label => place;

  @override
  Future<List<BackupFile>> list({String prefix = ''}) async {
    final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'list',
      {'subdir': subdir, 'prefix': prefix},
    );
    return [
      for (final r in rows ?? const <Map<Object?, Object?>>[])
        BackupFile(r['name']! as String, r['uri']! as String),
    ];
  }

  @override
  Future<String> write(String name, Uint8List bytes) async {
    final root = await _tempRoot();
    final dir = await Directory(
      p.join(root.path, 'backups'),
    ).create(recursive: true).then((d) => d.createTemp('bk_'));
    try {
      final tmp = File(p.join(dir.path, name));
      await tmp.writeAsBytes(bytes, flush: true);
      final res = await _channel.invokeMapMethod<String, String>('publish', {
        'path': tmp.path,
        'name': name,
        'subdir': subdir,
      });
      return res?['location'] ?? '$place/$name';
    } finally {
      try {
        await dir.delete(recursive: true);
      } on Object {
        // Cache folder; the OS cleans it eventually.
      }
    }
  }

  @override
  Future<Uint8List> read(BackupFile file) async {
    final bytes = await _channel.invokeMethod<Uint8List>('read', {
      'uri': file.ref,
    });
    if (bytes == null) throw const FileSystemException('Backup not readable');
    return bytes;
  }

  @override
  Future<void> delete(BackupFile file) async {
    await _channel.invokeMethod<void>('delete', {'uri': file.ref});
  }
}
