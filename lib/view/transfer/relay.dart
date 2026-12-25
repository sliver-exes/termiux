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
  // One stat for the root only: list() already reports each child's type
  // and size, so nothing below the root is stat'ed again.
  final root = await _scan(src, from, await src.stat(from));
  final total = root.size;
  var done = 0;

  Future<void> copy(_Node n, String b) async {
    if (cancel.isCancelled) throw const RelayCancelled();
    if (n.isDir) {
      try {
        await dst.mkdir(b);
      } on Object {
        // The folder may already exist.
      }
      for (final c in n.children) {
        await copy(c, joinRemote(b, c.name));
      }
      return;
    }
    final base = done;
    final data = src.read(n.path).map((chunk) {
      if (cancel.isCancelled) throw const RelayCancelled();
      return chunk;
    });
    await dst.write(
      b,
      data,
      onProgress: (written) {
        done = base + written;
        onProgress(done, total);
      },
    );
    done = base + n.size;
    onProgress(done, total);
  }

  await copy(root, to);
}

class _Node {
  _Node(
    this.name,
    this.path,
    this.isDir,
    this.size, [
    this.children = const [],
  ]);
  final String name;
  final String path;
  final bool isDir;

  /// File size, or the sum of everything below for a folder.
  final int size;
  final List<_Node> children;
}

Future<_Node> _scan(SftpClient c, String path, SftpEntry st) async {
  if (!st.isDirectory) return _Node(st.name, path, false, st.size);
  final kids = <_Node>[];
  var sum = 0;
  for (final e in await c.list(path)) {
    if (_isFolderLink(e)) continue;
    final k = await _scan(c, joinRemote(path, e.name), e);
    kids.add(k);
    sum += k.size;
  }
  return _Node(st.name, path, true, sum, kids);
}

/// A link to a folder is listed as a folder, and may point back up the tree.
bool _isFolderLink(SftpEntry e) => e.isSymlink && e.isDirectory;
