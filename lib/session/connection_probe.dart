import 'dart:async';

import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/ssh_connector.dart';

/// Checks that [conn] still answers: runs `true` on a new channel and waits
/// at most [timeout]. Only silence counts as dead; any answer, even an error
/// from a server that refuses commands, means the link works. A connection
/// that cannot run commands (not [SshRemoteOps]) is assumed alive.
Future<bool> connectionAlive(
  SshConnection conn, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  if (conn is! SshRemoteOps) return true;
  try {
    await (conn as SshRemoteOps)
        .exec('true', timeout: timeout + const Duration(seconds: 5))
        .timeout(timeout);
    return true;
  } on TimeoutException {
    return false;
  } on Object {
    return true;
  }
}
