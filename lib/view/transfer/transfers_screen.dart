import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_progress.dart';
import 'package:termiux/ui/widgets/b_status_dot.dart';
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
    final hostKey = d.connection == null ? null : openSshHostKey(d.connection!);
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Transfers'),
      actions: [
        ValueListenableBuilder<int>(
          valueListenable: _c.structure,
          builder: (_, _, _) => _c.records.any((r) => !r.isRunning)
              ? TextButton(
                  key: const Key('clearFinished'),
                  onPressed: _c.clearFinished,
                  child: const Text('Clear finished'),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
    body: ValueListenableBuilder<int>(
      valueListenable: _c.structure,
      builder: (context, _, _) {
        final records = _c.records;
        if (records.isEmpty) {
          return const BEmptyState(
            icon: Icons.swap_vert_rounded,
            title: 'No transfers yet',
            text: 'Uploads and downloads show up here.',
          );
        }
        return ListView.builder(
          itemCount: records.length,
          findChildIndexCallback: (k) {
            final id = (k as ValueKey<String>).value;
            final i = records.indexWhere((r) => 'transfer-${r.id}' == id);
            return i < 0 ? null : i;
          },
          itemBuilder: (_, i) {
            final r = records[i];
            return _TransferTile(
              key: ValueKey('transfer-${r.id}'),
              record: r,
              controller: _c,
              onReattach: () => unawaited(_reattach(r)),
              onRetry: () => unawaited(_retry(r)),
            );
          },
        );
      },
    ),
  );
}

/// One row. Listens to its own record, so a poll repaints only the rows whose
/// fields changed.
class _TransferTile extends StatelessWidget {
  const _TransferTile({
    super.key,
    required this.record,
    required this.controller,
    required this.onReattach,
    required this.onRetry,
  });

  final TransferRecord record;
  final TransfersController controller;
  final VoidCallback onReattach;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: record,
    builder: (context, _) => _body(context, record),
  );

  Widget _body(BuildContext context, TransferRecord r) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    final n = r.paths.length;
    final what = n == 1 ? r.paths.first.split('/').last : '$n items';
    final watched = controller.isWatched(r);
    final status = switch (r.status) {
      TransferStatus.running => r.statusText,
      TransferStatus.done => 'Done${r.cleanupOk ? '' : ' (cleanup pending)'}',
      TransferStatus.failed => 'Failed',
      TransferStatus.cancelled => 'Cancelled',
      TransferStatus.died => 'Stopped',
    };
    final dot = switch (r.status) {
      TransferStatus.running => b.accent,
      TransferStatus.done => b.p.ok,
      TransferStatus.failed || TransferStatus.died => b.p.bad,
      TransferStatus.cancelled => b.fg3,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: b.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.screen,
          vertical: AppSpace.rowV,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              what,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium!.copyWith(color: b.fg),
            ),
            const SizedBox(height: 2),
            Text(
              '${r.srcLabel} → ${r.dstLabel}:${r.destPath}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall!.copyWith(
                color: b.fg3Text,
                fontFamily: AppFont.mono,
              ),
            ),
            if (r.isRunning) ...[
              const SizedBox(height: 8),
              if (r.percent == 0)
                const BProgress.indeterminate(label: 'Transfer progress')
              else
                BProgress(value: r.percent / 100, label: 'Transfer progress'),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                BStatusDot(dot),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status,
                    style: text.bodySmall!.copyWith(color: b.fg2),
                  ),
                ),
              ],
            ),
            if (r.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  r.message,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall!.copyWith(color: b.p.bad),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (r.isRunning && watched)
                  BButton(
                    key: Key('cancel-${r.id}'),
                    label: 'Cancel',
                    primary: false,
                    onPressed: () => unawaited(controller.cancel(r)),
                  ),
                if (r.isRunning && !watched)
                  BButton(
                    key: Key('reattach-${r.id}'),
                    label: 'Re-attach',
                    primary: false,
                    onPressed: onReattach,
                  ),
                if (r.status == TransferStatus.failed ||
                    r.status == TransferStatus.died ||
                    r.status == TransferStatus.cancelled)
                  BButton(
                    key: Key('retry-${r.id}'),
                    label: 'Resume',
                    primary: false,
                    onPressed: onRetry,
                  ),
                if (!r.isRunning)
                  TextButton(
                    key: Key('remove-${r.id}'),
                    onPressed: () => unawaited(controller.remove(r)),
                    child: const Text('Remove'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
