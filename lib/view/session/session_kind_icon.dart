import 'package:flutter/material.dart';
import 'package:termiux/session/app_session.dart';

/// Terminal tabs get a terminal glyph and SFTP tabs a folder, everywhere a
/// session or a host-for-a-kind is listed.
IconData sessionKindIcon(SessionKind kind) => kind == SessionKind.sftp
    ? Icons.folder_rounded
    : Icons.terminal_rounded;

/// The 14 dp kind icon used inside tab chips, cards and lists.
Widget sessionKindGlyph(SessionKind kind, Color color) => Icon(
  sessionKindIcon(kind),
  key: Key('kindIcon_${kind.name}'),
  size: 14,
  color: color,
);
