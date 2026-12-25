import 'dart:convert';
import 'dart:typed_data';

import 'package:termiux/data/records/sync_record.dart';

/// Tombstones older than this are garbage-collected (remote file and local).
const tombstoneRetention = Duration(days: 90);

/// Which rclone remote and folder hold the vault.
class SyncConfig {
  const SyncConfig({required this.remote, required this.folder});

  /// rclone remote name without the colon, e.g. `gdrive`.
  final String remote;

  /// Folder inside the remote, no trailing slash; may be empty. (A leading
  /// slash is kept: it means an absolute path on SFTP and `:local:`.)
  final String folder;

  /// `remote:folder/termiux`.
  String get base {
    final f = folder.replaceAll(RegExp(r'/+$'), '');
    return f.isEmpty ? '$remote:termiux' : '$remote:$f/termiux';
  }

  String get label => folder.isEmpty ? '$remote:' : '$remote:$folder';

  Map<String, Object?> toJson() => {'remote': remote, 'folder': folder};

  factory SyncConfig.fromJson(Map<String, Object?> j) => SyncConfig(
    remote: j['remote']! as String,
    folder: j['folder'] as String? ?? '',
  );
}

/// A superseded records directory kept for a while after a passphrase change.
class RetiredDir {
  const RetiredDir(this.dir, this.deleteAfter);
  final String dir;

  /// Epoch ms after which a sync may delete it.
  final int deleteAfter;
}

/// How long the old generation stays after a passphrase change.
const retiredRetention = Duration(days: 30);

/// `vault.json`: everything a new device needs except the passphrase. No
/// secrets in clear: the salt and KDF parameters are public by design, the
/// check blob is a constant sealed under the derived key.
final RegExp _recordsDirName = RegExp(r'^records(-g[0-9]+)?$');

class VaultHeader {
  const VaultHeader({
    required this.kdf,
    required this.salt,
    required this.check,
    required this.vaultId,
    required this.recordsDir,
    required this.generation,
    required this.createdAt,
    required this.updatedAt,
    this.retired = const <RetiredDir>[],
    this.format = currentFormat,
  });

  static const currentFormat = 1;

  final int format;
  final String kdf;
  final Uint8List salt;
  final Uint8List check;

  /// Random id, so a device notices the folder now holds a different vault.
  final String vaultId;

  /// Records directory under `termiux/`. `records` at first; a passphrase
  /// change writes `records-g<generation>` and then points the header at it.
  final String recordsDir;
  final int generation;
  final int createdAt;
  final int updatedAt;

  /// Old `records-g<n>` directories and when they may be deleted.
  final List<RetiredDir> retired;

  VaultHeader copyWith({
    String? kdf,
    Uint8List? salt,
    Uint8List? check,
    String? recordsDir,
    int? generation,
    int? updatedAt,
    List<RetiredDir>? retired,
  }) => VaultHeader(
    format: format,
    kdf: kdf ?? this.kdf,
    salt: salt ?? this.salt,
    check: check ?? this.check,
    vaultId: vaultId,
    recordsDir: recordsDir ?? this.recordsDir,
    generation: generation ?? this.generation,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    retired: retired ?? this.retired,
  );

  String encode() => const JsonEncoder.withIndent('  ').convert({
    'format': format,
    'kdf': kdf,
    'salt': base64Encode(salt),
    'check': base64Encode(check),
    'vaultId': vaultId,
    'recordsDir': recordsDir,
    'generation': generation,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'retired': [
      for (final r in retired) {'dir': r.dir, 'deleteAfter': r.deleteAfter},
    ],
  });

  factory VaultHeader.decode(String text) {
    final Object? raw;
    try {
      raw = jsonDecode(text);
    } on FormatException {
      throw const SyncException('vault.json is not valid JSON');
    }
    if (raw is! Map<String, Object?>) {
      throw const SyncException('vault.json has an unexpected shape');
    }
    final format = (raw['format'] as num?)?.toInt() ?? 0;
    if (format != currentFormat) {
      throw SyncException(
        'This vault uses format $format; this app understands '
        '$currentFormat. Update Termiux.',
      );
    }
    try {
      final header = VaultHeader(
        format: format,
        kdf: raw['kdf']! as String,
        salt: base64Decode(raw['salt']! as String),
        check: base64Decode(raw['check']! as String),
        vaultId: raw['vaultId']! as String,
        recordsDir: raw['recordsDir'] as String? ?? 'records',
        generation: (raw['generation'] as num?)?.toInt() ?? 1,
        createdAt: (raw['createdAt']! as num).toInt(),
        updatedAt: (raw['updatedAt']! as num).toInt(),
        retired: [
          for (final r in (raw['retired'] as List? ?? const []))
            RetiredDir(
              (r as Map)['dir'] as String,
              (r['deleteAfter'] as num).toInt(),
            ),
        ],
      );
      // The header is not authenticated: only accept the directory names
      // this app writes, so it cannot point reads or purges elsewhere.
      final dirs = [header.recordsDir, for (final r in header.retired) r.dir];
      if (!dirs.every(_recordsDirName.hasMatch)) {
        throw const SyncException('vault.json names an invalid directory');
      }
      return header;
    } on TypeError {
      throw const SyncException('vault.json is incomplete');
    }
  }
}

/// Fingerprint of the version of a record this device knows about.
String recordStamp(SyncRecord r) => '${r.updatedAt}|${r.deviceId}';

class SyncException implements Exception {
  const SyncException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The passphrase did not open the vault's key-check blob.
class WrongPassphraseException extends SyncException {
  const WrongPassphraseException() : super('Wrong passphrase for this vault.');
}

/// Joined with a salt/KDF that differs from the saved one: the passphrase was
/// changed elsewhere.
class PassphraseChangedException extends SyncException {
  const PassphraseChangedException()
    : super(
        'The passphrase was changed on another device. '
        'Enter the new passphrase to join again.',
      );
}

class VaultExistsException extends SyncException {
  const VaultExistsException()
    : super('A Termiux vault already exists there. Join it instead.');
}

class NoVaultException extends SyncException {
  const NoVaultException() : super('No Termiux vault found in that folder.');
}

/// A backup made under a different vault needs its own passphrase.
class BackupPassphraseRequired extends SyncException {
  const BackupPassphraseRequired()
    : super('This backup is from another vault. Enter its passphrase.');
}

/// An import in replace mode would delete more than the guard allows.
class MassDeleteException extends SyncException {
  const MassDeleteException(this.count)
    : super('This would delete several items at once.');
  final int count;
}
