import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';

/// Opens the SFTP browser for [host]. Reuses a live SFTP session of the host,
/// opens SFTP on an existing terminal connection, or runs the connect flow.
Future<void> openSftp(BuildContext context, Host host) async {
  final manager = SessionManager.instance;
  var session = manager.find(host, SessionKind.sftp);
  if (session == null) {
    final term = manager.find(host, SessionKind.terminal);
    final conn = term?.connection;
    if (conn != null) {
      try {
        final client = await conn.openSftp();
        session = manager.create(host, SessionKind.sftp)
          ..attach(conn, sftpClient: client, ownsConnection: false);
      } on Object {
        session = null; // fall through to a normal connect
      }
    }
  }
  if (session == null) {
    if (!context.mounted) return;
    session = await connectSession(context, host, SessionKind.sftp);
  }
  if (session == null || !context.mounted) return;
  await showSftpSession(context, session);
}

/// Pushes the browser for an existing SFTP [session].
Future<void> showSftpSession(BuildContext context, AppSession session) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SftpScreen(title: session.title, client: session.sftp!),
      ),
    );
