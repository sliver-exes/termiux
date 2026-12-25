import 'dart:async';
import 'dart:typed_data';

import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/tx_error_message.dart';
import 'package:termiux/src/rust/api/common.dart' as rc;
import 'package:termiux/src/rust/api/error.dart';
import 'package:termiux/src/rust/api/sftp.dart' as rs;

/// Progress of an upload or download.
class SftpProgress {
  const SftpProgress(this.transferred, this.total, this.done);
  final int transferred;

  /// 0 when unknown.
  final int total;
  final bool done;
}

/// Cancels a running upload or download.
class SftpCancel {
  final rc.CancelToken _token = rc.CancelToken();
  void cancel() => _token.cancel();
  bool get isCancelled => _token.isCancelled();
}

/// [SftpClient] over the Rust core (russh-sftp), plus the extras the SFTP
/// screen needs: chmod, symlinks, recursive delete, progress transfers.
class RustSftpClient implements SftpClient {
  RustSftpClient(this._h);
  final rs.SftpHandle _h;

  Future<T> _g<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on TxError catch (e) {
      throw SftpException(txErrorMessage(e));
    }
  }

  static SftpEntry _entry(rs.SftpEntryInfo e) => SftpEntry(
    name: e.name,
    isDirectory: e.isDir,
    isSymlink: e.isSymlink,
    size: e.size.toInt(),
    modified: e.modifiedSecs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            e.modifiedSecs!.toInt() * 1000,
            isUtc: true,
          ),
    permissions: e.permissions,
  );

  @override
  Future<List<SftpEntry>> list(String path) =>
      _g(() async => [for (final e in await _h.list(path: path)) _entry(e)]);

  @override
  Future<SftpEntry> stat(String path) =>
      _g(() async => _entry(await _h.stat(path: path)));

  /// Pulls one chunk at a time from the Rust reader, which reads at most a
  /// few chunks ahead. Cancelling the subscription stops the reader.
  @override
  Stream<Uint8List> read(String path, {int offset = 0}) async* {
    final token = rc.CancelToken();
    try {
      final r = await _g(
        () => _h.openReader(
          path: path,
          offset: BigInt.from(offset),
          cancel: token,
        ),
      );
      while (true) {
        final chunk = await _g(r.nextChunk);
        if (chunk == null) break;
        yield chunk;
      }
    } finally {
      token.cancel();
    }
  }

  @override
  Future<void> write(
    String path,
    Stream<List<int>> data, {
    void Function(int written)? onProgress,
  }) => _g(() async {
    final w = await _h.openWriter(path: path);
    await for (final chunk in data) {
      final total = await w.write(data: chunk);
      onProgress?.call(total.toInt());
    }
    await w.finish();
  });

  @override
  Future<void> mkdir(String path) => _g(() => _h.mkdir(path: path));

  @override
  Future<void> remove(String path) => _g(() async {
    final e = await _h.stat(path: path);
    if (e.isDir && !e.isSymlink) {
      await _h.removeDir(path: path);
    } else {
      await _h.removeFile(path: path);
    }
  });

  @override
  Future<void> rename(String from, String to) =>
      _g(() => _h.rename(from: from, to: to));

  @override
  Future<void> close() => _g(() => _h.close());

  /// Deletes a file or a whole directory tree (links are not followed).
  Future<void> deleteRecursive(String path) =>
      _g(() => _h.deleteRecursive(path: path));

  /// [mode] are the permission bits, for example `0x1ed` (octal 755).
  Future<void> chmod(String path, int mode) =>
      _g(() => _h.chmod(path: path, mode: mode));

  Future<void> symlink(String target, String linkPath) =>
      _g(() => _h.symlink(target: target, linkPath: linkPath));

  Future<String> readLink(String path) => _g(() => _h.readLink(path: path));
  Future<bool> exists(String path) => _g(() => _h.exists(path: path));
  Future<String> canonicalize(String path) =>
      _g(() => _h.canonicalize(path: path));

  Future<String> readText(String path, {int maxBytes = 1 << 20}) =>
      _g(() => _h.readText(path: path, maxBytes: BigInt.from(maxBytes)));
  Future<void> writeText(String path, String text) =>
      _g(() => _h.writeText(path: path, text: text));

  Stream<SftpProgress> download(
    String remotePath,
    String localPath, {
    SftpCancel? cancel,
  }) => _progress(
    _h.download(
      remotePath: remotePath,
      localPath: localPath,
      cancel: (cancel ?? SftpCancel())._token,
    ),
  );

  Stream<SftpProgress> upload(
    String localPath,
    String remotePath, {
    SftpCancel? cancel,
  }) => _progress(
    _h.upload(
      localPath: localPath,
      remotePath: remotePath,
      cancel: (cancel ?? SftpCancel())._token,
    ),
  );

  Stream<SftpProgress> _progress(Stream<rs.TransferProgress> s) => s
      .map((p) => SftpProgress(p.transferred.toInt(), p.total.toInt(), p.done))
      .handleError((Object e) {
        if (e is TxError_Cancelled) throw const SftpException('Cancelled');
        throw e is TxError ? SftpException(txErrorMessage(e)) : e;
      });
}
