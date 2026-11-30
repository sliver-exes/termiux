import 'package:flutter/material.dart';

import 'package:termiux/data/models/host.dart';

/// What the user chose when a host already exists for user@host:port.
enum DuplicateChoice { openExisting, saveAnyway }

/// The saved host that already points at user@[address]:[port], if any. The
/// address compares case-insensitively; [exceptId] is the host being edited.
Host? findDuplicateHost(
  Iterable<Host> hosts, {
  required String address,
  required int port,
  required String username,
  String? exceptId,
}) {
  final a = address.trim().toLowerCase();
  final u = username.trim();
  for (final h in hosts) {
    if (h.id != exceptId &&
        h.address.trim().toLowerCase() == a &&
        h.port == port &&
        h.username.trim() == u) {
      return h;
    }
  }
  return null;
}

/// "Open existing / Save anyway" sheet. Null when dismissed.
Future<DuplicateChoice?> askDuplicateHost(BuildContext context, Host existing) {
  final name = existing.label.isEmpty ? existing.address : existing.label;
  return showDialog<DuplicateChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('duplicateHost'),
      title: const Text('Host already exists'),
      content: Text('"$name" already uses this user, address and port.'),
      actions: [
        TextButton(
          key: const Key('duplicateSaveAnyway'),
          onPressed: () => Navigator.pop(ctx, DuplicateChoice.saveAnyway),
          child: const Text('Save anyway'),
        ),
        TextButton(
          key: const Key('duplicateOpenExisting'),
          onPressed: () => Navigator.pop(ctx, DuplicateChoice.openExisting),
          child: const Text('Open existing'),
        ),
      ],
    ),
  );
}
