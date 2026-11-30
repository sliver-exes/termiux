import 'package:flutter/material.dart';

import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/view/sftp/sftp_tabs_screen.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

/// Shows [session] in the screen of its kind. If the other kind's screen is
/// open it is swapped in place (no stack growth); both screens list every
/// session in one tab strip, and the sessions themselves stay alive.
Future<void> showSession(BuildContext context, AppSession session) async {
  final manager = SessionManager.instance;
  if (session.isTerminal) {
    manager.selectTerminal(session);
  } else {
    manager.selectSftp(session);
  }
  if (manager.openScreen == session.kind) return;
  final route = MaterialPageRoute<void>(
    builder: (_) => session.isTerminal
        ? const TerminalTabsScreen()
        : const SftpTabsScreen(),
  );
  // Root navigator: the screen covers the shell's bottom navigation.
  final nav = Navigator.of(context, rootNavigator: true);
  if (manager.openScreen != null) {
    await nav.pushReplacement(route);
  } else {
    await nav.push(route);
  }
}

/// Registers the open session screen of [screenKind] for its lifetime
/// (initState to dispose). The screens do it so a swap never clears the
/// newer screen.
mixin SessionScreenRegistration<T extends StatefulWidget> on State<T> {
  SessionKind get screenKind;

  @override
  void initState() {
    super.initState();
    SessionManager.instance.openScreen = screenKind;
  }

  @override
  void dispose() {
    final m = SessionManager.instance;
    if (m.openScreen == screenKind) m.openScreen = null;
    super.dispose();
  }
}
