import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';

/// A live session with SFTP for [host]: reuses an open SFTP session, opens
/// SFTP on an open terminal connection, or runs the connect flow.
Future<AppSession?> sftpSessionFor(BuildContext context, Host host) async {
  final manager = SessionManager.instance;
  final open = manager.find(host, SessionKind.sftp);
  if (open != null && open.isLive && open.sftp != null) return open;
  final term = manager.find(host, SessionKind.terminal);
  final conn = term?.connection;
  if (term != null && term.isLive && conn != null) {
    try {
      final client = await conn.openSftp();
      return manager.create(host, SessionKind.sftp)
        ..attach(conn, sftpClient: client, ownsConnection: false);
    } on Object {
      // Fall through to a normal connect.
    }
  }
  if (!context.mounted) return null;
  return connectSession(context, host, SessionKind.sftp);
}
