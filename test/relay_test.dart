import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/testing/fakes.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/transfer/relay.dart';

/// `/src/loop` is a link to `/src`, listed as a folder like the Rust client does.
class _LoopSftp extends InMemorySftpClient {
  _LoopSftp() : super(files: {'/src/a.txt': [1, 2, 3]});

  @override
  Future<List<SftpEntry>> list(String path) async => [
    ...await super.list(path),
    if (path == '/src' || path == '/src/loop')
      const SftpEntry(name: 'loop', isDirectory: true, isSymlink: true),
  ];

  @override
  Future<SftpEntry> stat(String path) async {
    if (path.endsWith('/loop')) {
      return const SftpEntry(name: 'loop', isDirectory: true, isSymlink: true);
    }
    return super.stat(path);
  }
}

void main() {
  test('relay skips symlinks to folders instead of looping', () async {
    final src = _LoopSftp();
    final dst = InMemorySftpClient();
    await dst.mkdir('/dst');
    await relayCopy(
      src: src,
      from: '/src',
      dst: dst,
      to: '/dst',
      cancel: TransferCancel(),
      onProgress: (_, _) {},
    ).timeout(const Duration(seconds: 5));
    expect((await dst.list('/dst')).map((e) => e.name), ['a.txt']);
  });
}
