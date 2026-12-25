// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:termiux/sftp/rust_sftp_client.dart';
import 'package:termiux/sftp/sftp_client.dart';

/// Implemented by clients that can chmod (the Rust one is checked directly).
abstract interface class SftpChmod {
  Future<void> chmod(String path, int mode);
}

/// Cancel flag for a transfer, independent of the Rust core.
class TransferCancel {
  bool _cancelled = false;
  final List<void Function()> _hooks = [];
  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final h in _hooks) {
      h();
    }
  }

  void onCancel(void Function() hook) {
    _hooks.add(hook);
    if (_cancelled) hook();
  }
}

/// What the SFTP browser needs on top of [SftpClient]: uses the Rust core's
/// native calls when present, plain stream fallbacks otherwise.
class SftpOps {
  SftpOps(this.client);
  final SftpClient client;

  Future<String> home() async {
    final c = client;
    if (c is RustSftpClient) {
      try {
        return await c.canonicalize('.');
      } on Object {
        return '/';
      }
    }
    return '/';
  }

  Future<void> chmod(String path, int mode) {
    final c = client;
    if (c is SftpChmod) return (c as SftpChmod).chmod(path, mode);
    if (c is RustSftpClient) return c.chmod(path, mode);
    throw const SftpException('chmod is not supported here');
  }

  Future<void> deleteRecursive(String path) async {
    final c = client;
    if (c is RustSftpClient) return c.deleteRecursive(path);
    final st = await c.stat(path);
    if (st.isDirectory) {
      for (final e in await c.list(path)) {
        await deleteRecursive(joinRemote(path, e.name));
      }
    }
    await c.remove(path);
  }

  Future<String> readText(String path, {int maxBytes = 262144}) async {
    final st = await client.stat(path);
    if (st.size > maxBytes) {
      throw SftpException('File is larger than ${maxBytes ~/ 1024} KB');
    }
    final bytes = <int>[];
    await for (final chunk in client.read(path)) {
      bytes.addAll(chunk);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const SftpException(
        'File is not valid UTF-8 text and cannot be edited',
      );
    }
  }

  Future<void> writeText(String path, String text) =>
      client.write(path, Stream.value(utf8.encode(text)));

  Stream<SftpProgress> upload(
    String local,
    String remote,
    TransferCancel cancel,
  ) {
    final c = client;
    if (c is RustSftpClient) {
      final native = SftpCancel();
      cancel.onCancel(native.cancel);
      return c.upload(local, remote, cancel: native);
    }
    return _generic(() async* {
      final file = File(local);
      final total = await file.length();
      var sent = 0;
      final ctl = StreamController<SftpProgress>();
      final input = file.openRead().map((chunk) {
        if (cancel.isCancelled) throw const SftpException('Cancelled');
        return chunk;
      });
      unawaited(
        c
            .write(
              remote,
              input,
              onProgress: (n) {
                sent = n;
                ctl.add(SftpProgress(sent, total, false));
              },
            )
            .then((_) {
              ctl.add(SftpProgress(total, total, true));
              return ctl.close();
            })
            .catchError((Object e) {
              ctl.addError(e);
              return ctl.close();
            }),
      );
      yield* ctl.stream;
    });
  }

  Stream<SftpProgress> download(
    String remote,
    String local,
    TransferCancel cancel,
  ) {
    final c = client;
    if (c is RustSftpClient) {
      final native = SftpCancel();
      cancel.onCancel(native.cancel);
      return c.download(remote, local, cancel: native);
    }
    return _generic(() async* {
      final total = (await c.stat(remote)).size;
      final sink = File(local).openWrite();
      var got = 0;
      try {
        await for (final chunk in c.read(remote)) {
          if (cancel.isCancelled) throw const SftpException('Cancelled');
          sink.add(chunk);
          got += chunk.length;
          yield SftpProgress(got, total, false);
        }
      } finally {
        await sink.close();
      }
      yield SftpProgress(got, total, true);
    });
  }

  Stream<SftpProgress> _generic(Stream<SftpProgress> Function() body) => body();
}

String joinRemote(String dir, String name) =>
    dir == '/' ? '/$name' : '$dir/$name';

String parentRemote(String path) {
  if (path == '/' || path.isEmpty) return '/';
  final i = path.lastIndexOf('/');
  return i <= 0 ? '/' : path.substring(0, i);
}

/// Local file picking of the SFTP screen, behind an interface so widget
/// tests can fake the picker. Downloads go through `DownloadSink`.
abstract interface class SftpLocalIo {
  /// Files to upload; empty when cancelled.
  Future<List<String>> pickUploads();
}

class DefaultSftpLocalIo implements SftpLocalIo {
  const DefaultSftpLocalIo();

  @override
  Future<List<String>> pickUploads() async {
    final files = await FilePicker.pickFiles();
    return [
      for (final f in files)
        if (f.path != null) f.path!,
    ];
  }
}
