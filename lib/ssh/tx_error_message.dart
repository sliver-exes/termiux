import 'package:termiux/src/rust/api/error.dart';

/// User-facing text for a Rust [TxError]. Mirrors the thiserror Display
/// strings in rust/src/api/error.rs; the generated toString() would print
/// debug text such as `TxError.sftp(field0: ...)`.
String txErrorMessage(TxError e) => switch (e) {
  TxError_AuthFailed() => 'Authentication failed',
  TxError_HostKeyRejected(:final host, :final port) =>
    'Host key rejected for $host:$port',
  TxError_Connect(:final field0) => 'Connection failed: $field0',
  TxError_Ssh(:final field0) => 'SSH error: $field0',
  TxError_Sftp(:final field0) => 'SFTP error: $field0',
  TxError_Io(:final field0) => 'I/O error: $field0',
  TxError_Key(:final field0) => 'Key error: $field0',
  TxError_PassphraseRequired() => 'A passphrase is required',
  TxError_WrongPassphrase() => 'Wrong passphrase',
  TxError_Vault(:final field0) => 'Vault error: $field0',
  TxError_Cancelled() => 'Cancelled',
  TxError_DestUnreachable(:final host, :final port) =>
    'Destination $host:$port is not reachable from the source host',
  TxError_MissingTool(:final field0) =>
    'Missing tool on the source host: $field0',
  TxError_Transfer(:final field0) => 'Transfer failed: $field0',
};
