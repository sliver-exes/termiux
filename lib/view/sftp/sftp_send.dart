import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_progress.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/transfer/relay.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';
import 'package:termiux/view/transfer/transfers.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';

String _name(Host h) => h.label.isEmpty ? h.address : h.label;

/// Sends [entries] of [from]'s current folder into [to]'s current folder.
/// Same engine as the dual-pane screen: a detached rsync on the source server
/// (listed in Transfers); the phone relay only as a warned fallback.
Future<void> sendSftpSelection(
  BuildContext context, {
  required AppSession from,
  required AppSession to,
  required List<SftpEntry> entries,
  TransfersController? controller,
}) async {
  final transfers = controller ?? TransfersController.instance;
  await transfers.load();
  final paths = [for (final e in entries) joinRemote(from.sftpPath, e.name)]
    ..sort();
  final dstPath = to.sftpPath;
  if (!context.mounted) return;
  final addr = await _confirm(context, from.host, to.host, paths.length, dstPath);
  if (addr == null || !context.mounted) return;
  final conn = from.connection;
  final dconn = to.connection;
  final hostKey = dconn == null ? null : openSshHostKey(dconn);
  if (conn is! SshRemoteOps || hostKey == null) {
    await _offerRelay(
      context,
      'This connection cannot run a direct transfer.',
      from,
      to,
      paths,
    );
    return;
  }
  try {
    final creds = Services.instance.credentials.resolve(to.host);
    final ops = conn as SshRemoteOps;
    final job = await ops.startDetachedTransfer(
      dest: TransferDestination(
        host: addr,
        port: to.host.port,
        username: creds.username,
        hostKeyOpenssh: hostKey,
      ),
      destination: dconn,
      sourcePaths: paths,
      destPath: dstPath,
    );
    await transfers.add(
      TransferRecord(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        srcHostId: from.host.id,
        srcLabel: _name(from.host),
        dstHostId: to.host.id,
        dstLabel: _name(to.host),
        dstAddress: addr,
        paths: paths,
        destPath: dstPath,
        job: job,
        startedAt: DateTime.now(),
      ),
      source: ops,
      destination: dconn,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(
            'Transfer started on the source server. It keeps running if '
            'you close the app.',
          ),
          action: SnackBarAction(
            label: 'Transfers',
            onPressed: () => unawaited(openTransfers(context)),
          ),
        ),
      );
  } on Object catch (e) {
    if (!context.mounted) return;
    await _offerRelay(context, '$e', from, to, paths);
  }
}

/// Returns the destination address as the source reaches it, or null.
Future<String?> _confirm(
  BuildContext context,
  Host src,
  Host dst,
  int count,
  String to,
) {
  final addr = TextEditingController(text: dst.address);
  return showBDialog<String>(
    context: context,
    builder: (ctx) => BDialog(
      title: const Text('Transfer to tab'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count item${count == 1 ? '' : 's'} from ${_name(src)} to '
            '${_name(dst)}:$to. The data goes straight from ${_name(src)} '
            'to ${_name(dst)}, not through this phone.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('destAddr'),
            controller: addr,
            decoration: InputDecoration(
              labelText: 'Address of ${_name(dst)} as ${_name(src)} sees it',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('startTransfer'),
          onPressed: () => Navigator.of(ctx).pop(addr.text.trim()),
          child: const Text('Start'),
        ),
      ],
    ),
  ).whenComplete(addr.dispose);
}

Future<void> _offerRelay(
  BuildContext context,
  String why,
  AppSession from,
  AppSession to,
  List<String> paths,
) async {
  final go = await showBDialog<bool>(
    context: context,
    builder: (ctx) => BDialog(
      title: const Text('Direct transfer not possible'),
      content: Text(
        '$why\n\nYou can relay through this phone instead. Every byte then '
        'passes through the phone: it is slow, uses the phone\'s data and '
        'stops if the app closes or the phone sleeps. Not meant for large '
        'data.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('relayAnyway'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Relay through phone'),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  final src = from.sftp;
  final dst = to.sftp;
  if (src == null || dst == null) return;
  final cancel = TransferCancel();
  final note = ValueNotifier<String>('Starting');
  unawaited(
    showBDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => BDialog(
        title: const Text('Relaying through this phone'),
        content: ValueListenableBuilder<String>(
          valueListenable: note,
          builder: (_, v, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [const BProgress.indeterminate(), Text(v)],
          ),
        ),
        actions: [
          TextButton(onPressed: cancel.cancel, child: const Text('Cancel')),
        ],
      ),
    ),
  );
  String? failure;
  try {
    for (final path in paths) {
      final name = path.split('/').where((s) => s.isNotEmpty).last;
      await relayCopy(
        src: src,
        from: path,
        dst: dst,
        to: joinRemote(to.sftpPath, name),
        cancel: cancel,
        onProgress: (done, total) => note.value = '$name: $done of $total B',
      );
    }
  } on RelayCancelled {
    failure = 'Relay cancelled.';
  } on Object catch (e) {
    failure = '$e';
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  note.dispose();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(failure ?? 'Copied through this phone.')));
}
