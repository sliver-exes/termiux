import 'dart:async';

import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';

class RelayCancelled implements Exception {
  const RelayCancelled();
  @override
  String toString() => 'Transfer cancelled';
}

/// Phone relay: copies [from] on [src] to [to] on [dst] by streaming SFTP
/// reads into SFTP writes. Every byte passes through this device, so it is
/// only the fallback when the destination is unreachable from the source.
/// Folders are copied recursively, without following symlinks to folders.
/// [onProgress] gets (done, total) bytes.
Future<void> relayCopy({
  required SftpClient src,
  required String from,
  required SftpClient dst,
  required String to,
  required TransferCancel cancel,
  required void Function(int done, int total) onProgress,
}) async {
  final total = await _sizeOf(src, from);
  var done = 0;

  Future<void> copy(String a, String b) async {
    if (cancel.isCancelled) throw const RelayCancelled();
    final st = await src.stat(a);
    if (st.isDirectory) {
      try {
        await dst.mkdir(b);
      } on Object {
        // The folder may already exist.
      }
      for (final e in await src.list(a)) {
        if (_isFolderLink(e)) continue;
        await copy(joinRemote(a, e.name), joinRemote(b, e.name));
      }
      return;
    }
    final base = done;
    final data = src.read(a).map((chunk) {
      if (cancel.isCancelled) throw const RelayCancelled();
      return chunk;
    });
    await dst.write(
      b,
      data,
      onProgress: (n) {
        done = base + n;
        onProgress(done, total);
      },
    );
    done = base + st.size;
    onProgress(done, total);
  }

  await copy(from, to);
}

Future<int> _sizeOf(SftpClient c, String path) async {
  final st = await c.stat(path);
  if (!st.isDirectory) return st.size;
  var sum = 0;
  for (final e in await c.list(path)) {
    if (_isFolderLink(e)) continue;
    sum += await _sizeOf(c, joinRemote(path, e.name));
  }
  return sum;
}

/// A link to a folder is listed as a folder, and may point back up the tree.
bool _isFolderLink(SftpEntry e) => e.isSymlink && e.isDirectory;
