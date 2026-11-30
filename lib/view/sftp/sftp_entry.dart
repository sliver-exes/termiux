import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_tabs_screen.dart';

/// Opens the SFTP browser for [host]. Reuses a live SFTP session of the host,
/// opens SFTP on an existing terminal connection, or runs the connect flow.
///
/// With [forceNew] it always opens a new SFTP tab (reusing the terminal's
/// connection when there is one) instead of selecting an existing one.
Future<void> openSftp(
  BuildContext context,
  Host host, {
  bool forceNew = false,
}) async {
  final manager = SessionManager.instance;
  var session = forceNew ? null : manager.find(host, SessionKind.sftp);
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

/// Shows the tabbed SFTP screen with [session] selected.
Future<void> showSftpSession(BuildContext context, AppSession session) =>
    showSftpTabs(context, session);
