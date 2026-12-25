import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/view/transfer/host_session.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';
import 'package:termiux/view/transfer/transfers.dart';

Future<void> openTransfers(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const TransfersScreen()));

/// Server-to-server copies with live progress. Copies run on the source host,
/// so this list survives an app restart: running ones can be re-attached.
class TransfersScreen extends StatefulWidget {
  const TransfersScreen({super.key, this.controller, this.hosts});

  final TransfersController? controller;
  final List<Host>? hosts;

  @override
  State<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends State<TransfersScreen> {
  late final TransfersController _c =
      widget.controller ?? TransfersController.instance;

  List<Host> get _hosts => widget.hosts ?? Services.instance.hosts.list();

  Host? _host(String id) {
    for (final h in _hosts) {
      if (h.id == id) return h;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_c.load());
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _reattach(TransferRecord r) async {
    final host = _host(r.srcHostId);
    if (host == null) {
      _toast('The source host is no longer in the vault.');
      return;
    }
    final s = await sftpSessionFor(context, host);
    if (!mounted) return;
    final conn = s?.connection;
    if (conn is! SshRemoteOps) {
      _toast('Could not connect to ${r.srcLabel}.');
      return;
    }
    // Without the destination a finished copy cannot have its temporary key
    // removed there, so it is opened too; declining just leaves cleanup pending.
    final dst = _host(r.dstHostId);
    final d = dst == null ? null : await sftpSessionFor(context, dst);
    if (!mounted) return;
    _c.watch(r, conn as SshRemoteOps, destination: d?.connection);
  }

  Future<void> _retry(TransferRecord r) async {
    final src = _host(r.srcHostId);
    final dst = _host(r.dstHostId);
    if (src == null || dst == null) {
      _toast('A host of this transfer is no longer in the vault.');
      return;
    }
    final s = await sftpSessionFor(context, src);
    if (s == null || !mounted) return;
    final d = await sftpSessionFor(context, dst);
    if (d == null || !mounted) return;
    final conn = s.connection;
    final hostKey = d.connection == null
        ? null
        : openSshHostKey(d.connection!);
    if (conn is! SshRemoteOps || hostKey == null) {
      _toast('This connection cannot run a direct transfer.');
      return;
    }
    try {
      final creds = Services.instance.credentials.resolve(dst);
      final job = await (conn as SshRemoteOps).startDetachedTransfer(
        dest: TransferDestination(
          host: r.dstAddress,
          port: dst.port,
          username: creds.username,
          hostKeyOpenssh: hostKey,
        ),
        destination: d.connection,
        sourcePaths: r.paths,
        destPath: r.destPath,
      );
      await _c.remove(r);
      await _c.add(
        TransferRecord(
          id: '${DateTime.now().microsecondsSinceEpoch}',
          srcHostId: r.srcHostId,
          srcLabel: r.srcLabel,
          dstHostId: r.dstHostId,
          dstLabel: r.dstLabel,
          dstAddress: r.dstAddress,
          paths: r.paths,
          destPath: r.destPath,
          job: job,
          startedAt: DateTime.now(),
        ),
        source: conn as SshRemoteOps,
        destination: d.connection,
      );
    } on Object catch (e) {
      _toast('$e');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Transfers'),
        actions: [
          if (_c.records.any((r) => !r.isRunning))
            TextButton(
              key: const Key('clearFinished'),
              onPressed: _c.clearFinished,
              child: const Text('Clear finished'),
            ),
        ],
      ),
      body: _c.records.isEmpty
          ? const EmptyState(
              icon: Icons.swap_vert_rounded,
              title: 'No transfers yet',
              text: 'Uploads and downloads show up here.',
            )
          : ListView.separated(
              itemCount: _c.records.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => _tile(_c.records[i]),
            ),
    ),
  );

  Widget _tile(TransferRecord r) {
    final n = r.paths.length;
    final what = n == 1 ? r.paths.first.split('/').last : '$n items';
    final watched = _c.isWatched(r);
    final status = switch (r.status) {
      TransferStatus.running =>
        r.percent == 0 && r.rate.isEmpty
            ? 'Starting'
            : '${r.percent}%  ·  ${r.rate}  ·  ETA ${r.eta}',
      TransferStatus.done => 'Done${r.cleanupOk ? '' : ' (cleanup pending)'}',
      TransferStatus.failed => 'Failed',
      TransferStatus.cancelled => 'Cancelled',
      TransferStatus.died => 'Stopped',
    };
    return Padding(
      key: Key('transfer-${r.id}'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$what  ${r.srcLabel} → ${r.dstLabel}:${r.destPath}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          if (r.isRunning)
            LinearProgressIndicator(
              value: r.percent == 0 ? null : r.percent / 100,
            ),
          const SizedBox(height: 4),
          Text(status),
          if (r.message.isNotEmpty)
            Text(
              r.message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              if (r.isRunning && watched)
                OutlinedButton(
                  key: Key('cancel-${r.id}'),
                  onPressed: () => unawaited(_c.cancel(r)),
                  child: const Text('Cancel'),
                ),
              if (r.isRunning && !watched)
                OutlinedButton(
                  key: Key('reattach-${r.id}'),
                  onPressed: () => unawaited(_reattach(r)),
                  child: const Text('Re-attach'),
                ),
              if (r.status == TransferStatus.failed ||
                  r.status == TransferStatus.died ||
                  r.status == TransferStatus.cancelled)
                OutlinedButton(
                  key: Key('retry-${r.id}'),
                  onPressed: () => unawaited(_retry(r)),
                  child: const Text('Resume'),
                ),
              if (!r.isRunning)
                TextButton(
                  key: Key('remove-${r.id}'),
                  onPressed: () => unawaited(_c.remove(r)),
                  child: const Text('Remove'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
