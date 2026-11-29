import 'dart:typed_data';

class SftpEntry {
  const SftpEntry({
    required this.name,
    required this.isDirectory,
    this.size = 0,
    this.modified,
    this.permissions,
    this.isSymlink = false,
  });
  final String name;
  final bool isDirectory;
  final bool isSymlink;
  final int size;
  final DateTime? modified;

  /// Unix mode bits (for example 0x1ed for 755), when the server gave them.
  final int? permissions;
}

class SftpException implements Exception {
  const SftpException(this.message);
  final String message;
  @override
  String toString() => 'SFTP: $message';
}

/// SFTP operations on one connection. Paths are remote POSIX paths. The real
/// implementation is the Rust core; tests use `InMemorySftpClient`.
abstract interface class SftpClient {
  /// Entries of directory [path] (no `.` or `..`).
  Future<List<SftpEntry>> list(String path);
  Future<SftpEntry> stat(String path);

  /// File contents as a stream of chunks, from byte [offset].
  Stream<Uint8List> read(String path, {int offset = 0});

  /// Writes [data] to [path] (creates or truncates). [onProgress] gets the
  /// total bytes written so far.
  Future<void> write(
    String path,
    Stream<List<int>> data, {
    void Function(int written)? onProgress,
  });

  Future<void> mkdir(String path);

  /// Removes a file, or an empty directory.
  Future<void> remove(String path);
  Future<void> rename(String from, String to);
  Future<void> close();
}
