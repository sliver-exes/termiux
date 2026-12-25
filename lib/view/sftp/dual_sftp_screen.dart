import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';
import 'package:termiux/ui/widgets/b_progress.dart';
import 'package:termiux/ui/widgets/b_row.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/transfer/host_session.dart';
import 'package:termiux/view/transfer/relay.dart';
import 'package:termiux/view/transfer/transfer_entry.dart';
import 'package:termiux/view/transfer/transfers.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';

Future<void> openDualSftp(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const DualSftpScreen()));

/// One side of the dual-pane browser: its own host and folder.
class _Pane extends ChangeNotifier {
  Host? host;
  AppSession? session;
  String path = '/';
  List<SftpEntry> entries = const [];
  bool loading = false;
  String? error;
  int loadSeq = 0;
  final Set<String> selected = {};

  SftpClient? get client => session?.sftp;

  /// Applies [f] and repaints only the widgets listening to this pane.
  void update(void Function() f) {
    f();
    notifyListeners();
  }
}

/// Two SFTP panes, each with its own host and folder (Termius style). On a
/// phone one pane shows at a time with a toggle; wide screens show both.
/// Selected items of one pane are copied into the other pane's folder
/// directly from server to server; the phone relay is a warned fallback.
class DualSftpScreen extends StatefulWidget {
  const DualSftpScreen({super.key, this.hosts, this.connect, this.controller});

  final List<Host>? hosts;

  /// Gives a connected session with SFTP for a host; defaults to the app's.
  final Future<AppSession?> Function(BuildContext, Host)? connect;
  final TransfersController? controller;

  @override
  State<DualSftpScreen> createState() => _DualSftpScreenState();
}

class _DualSftpScreenState extends State<DualSftpScreen> {
  static const _rowHeight = 56.0;
  final _panes = [_Pane(), _Pane()];
  int _active = 0;

  TransfersController get _transfers =>
      widget.controller ?? TransfersController.instance;
  List<Host> get _hosts => widget.hosts ?? Services.instance.hosts.list();

  @override
  void initState() {
    super.initState();
    unawaited(_transfers.load());
  }

  @override
  void dispose() {
    for (final p in _panes) {
      p.dispose();
    }
    super.dispose();
  }

  late final Listenable _anyPane = Listenable.merge(_panes);

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _chooseHost(int i) async {
    final host = await showBSheet<Host>(
      context: context,
      builder: (ctx) {
        final hosts = _hosts;
        if (hosts.isEmpty) {
          return const SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
              child: BEmptyState(
                icon: Icons.dns_outlined,
                title: 'No hosts yet',
                text: 'Add a host in the vault first.',
              ),
            ),
          );
        }
        final rowH = MediaQuery.textScalerOf(ctx).scale(_rowHeight);
        return SafeArea(
          child: SizedBox(
            height: math.min(hosts.length * rowH, 360),
            child: ListView.builder(
              itemExtent: rowH,
              itemCount: hosts.length,
              itemBuilder: (_, n) {
                final h = hosts[n];
                return BRow(
                  key: Key('host-${h.label}'),
                  leading: const Icon(Icons.dns_outlined),
                  title: h.label.isEmpty ? h.address : h.label,
                  subtitle: h.address,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.screen,
                    vertical: 6,
                  ),
                  onTap: () => Navigator.of(ctx).pop(h),
                );
              },
            ),
          ),
        );
      },
    );
    if (host == null || !mounted) return;
    final connect = widget.connect ?? sftpSessionFor;
    final s = await connect(context, host);
    if (s?.sftp == null || !mounted) return;
    final pane = _panes[i];
    pane.update(() {
      pane
        ..host = host
        ..session = s
        ..selected.clear();
    });
    final home = await SftpOps(s!.sftp!).home();
    await _load(i, home);
  }

  Future<void> _load(int i, String path) async {
    final pane = _panes[i];
    final client = pane.client;
    if (client == null) return;
    final seq = ++pane.loadSeq;
    pane.update(() {
      pane
        ..loading = true
        ..error = null;
    });
    try {
      final list = await client.list(path);
      list.sort((a, b) {
        if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      if (!mounted || seq != pane.loadSeq || !identical(client, pane.client)) {
        return;
      }
      pane.update(() {
        pane
          ..path = path
          ..entries = list
          ..selected.clear()
          ..loading = false;
      });
    } on Object catch (e) {
      if (!mounted || seq != pane.loadSeq || !identical(client, pane.client)) {
        return;
      }
      pane.update(() {
        pane
          ..loading = false
          ..error = '$e';
      });
    }
  }

  void _toggle(_Pane pane, SftpEntry e) => pane.update(() {
    if (!pane.selected.remove(e.name)) pane.selected.add(e.name);
  });

  bool get _canTransfer {
    final a = _panes[_active];
    final b = _panes[1 - _active];
    return a.selected.isNotEmpty && a.client != null && b.client != null;
  }

  Future<void> _transfer() async {
    final a = _panes[_active];
    final b = _panes[1 - _active];
    final srcHost = a.host;
    final dstHost = b.host;
    if (srcHost == null || dstHost == null) return;
    final paths = [for (final n in a.selected) joinRemote(a.path, n)]..sort();
    final addr = await _confirm(srcHost, dstHost, paths.length, b.path);
    if (addr == null || !mounted) return;
    final conn = a.session?.connection;
    final dconn = b.session?.connection;
    final hostKey = dconn == null ? null : openSshHostKey(dconn);
    if (conn is! SshRemoteOps || hostKey == null) {
      await _offerRelay(
        'This connection cannot run a direct transfer.',
        a,
        b,
        paths,
      );
      return;
    }
    try {
      final creds = Services.instance.credentials.resolve(dstHost);
      final ops = conn as SshRemoteOps;
      final job = await ops.startDetachedTransfer(
        dest: TransferDestination(
          host: addr,
          port: dstHost.port,
          username: creds.username,
          hostKeyOpenssh: hostKey,
        ),
        destination: dconn,
        sourcePaths: paths,
        destPath: b.path,
      );
      await _transfers.add(
        TransferRecord(
          id: '${DateTime.now().microsecondsSinceEpoch}',
          srcHostId: srcHost.id,
          srcLabel: _name(srcHost),
          dstHostId: dstHost.id,
          dstLabel: _name(dstHost),
          dstAddress: addr,
          paths: paths,
          destPath: b.path,
          job: job,
          startedAt: DateTime.now(),
        ),
        source: ops,
        destination: dconn,
      );
      if (!mounted) return;
      a.update(a.selected.clear);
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
      if (!mounted) return;
      await _offerRelay('$e', a, b, paths);
    }
  }

  String _name(Host h) => h.label.isEmpty ? h.address : h.label;

  /// Returns the destination address as the source reaches it, or null.
  Future<String?> _confirm(Host src, Host dst, int count, String to) {
    final addr = TextEditingController(text: dst.address);
    return showBDialog<String>(
      context: context,
      builder: (ctx) => BDialog(
        title: const Text('Transfer to other pane'),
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
    String why,
    _Pane a,
    _Pane b,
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
    if (go != true || !mounted) return;
    await _relay(a, b, paths);
  }

  Future<void> _relay(_Pane a, _Pane b, List<String> paths) async {
    final cancel = TransferCancel();
    final note = ValueNotifier<String>('Starting');
    BuildContext? dialogCtx;
    // Back must not dismiss the dialog: the final pop below closes exactly
    // this route, and nothing else.
    final dialog = showBDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogCtx = ctx;
        return PopScope(
          canPop: false,
          child: BDialog(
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
        );
      },
    );
    String? failure;
    try {
      for (final from in paths) {
        final name = from.split('/').where((s) => s.isNotEmpty).last;
        await relayCopy(
          src: a.client!,
          from: from,
          dst: b.client!,
          to: joinRemote(b.path, name),
          cancel: cancel,
          onProgress: (done, total) => note.value = '$name: $done of $total B',
        );
      }
    } on RelayCancelled {
      failure = 'Relay cancelled.';
    } on Object catch (e) {
      failure = '$e';
    }
    if (dialogCtx == null) await WidgetsBinding.instance.endOfFrame;
    final ctx = dialogCtx;
    if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
    await dialog;
    note.dispose();
    if (!mounted) return;
    _toast(failure ?? 'Copied through this phone.');
    a.update(a.selected.clear);
    unawaited(_load(1 - _active, b.path));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Dual SFTP'),
      actions: [
        // Only the badge follows the transfers; the panes do not rebuild.
        ListenableBuilder(
          listenable: _transfers,
          builder: (context, _) => IconButton(
            key: const Key('openTransfers'),
            tooltip: 'Transfers',
            onPressed: () => unawaited(openTransfers(context)),
            icon: Badge(
              isLabelVisible: _transfers.runningCount > 0,
              label: Text('${_transfers.runningCount}'),
              child: const Icon(Icons.swap_horiz_rounded),
            ),
          ),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 720) {
            return Row(
              children: [
                Expanded(child: _paneView(0)),
                VerticalDivider(width: 1, color: context.b.line),
                Expanded(child: _paneView(1)),
              ],
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.s8),
                child: ListenableBuilder(
                  listenable: _anyPane,
                  builder: (_, _) => SegmentedButton<int>(
                    key: const Key('paneToggle'),
                    segments: [
                      ButtonSegment(value: 0, label: Text(_title(0))),
                      ButtonSegment(value: 1, label: Text(_title(1))),
                    ],
                    selected: {_active},
                    onSelectionChanged: (s) =>
                        setState(() => _active = s.first),
                  ),
                ),
              ),
              // Both panes stay alive so the hidden one keeps its scroll.
              Expanded(
                child: IndexedStack(
                  index: _active,
                  children: [_paneView(0), _paneView(1)],
                ),
              ),
            ],
          );
        },
      ),
    ),
    bottomNavigationBar: ListenableBuilder(
      listenable: _anyPane,
      builder: (_, _) => _selectionBar() ?? const SizedBox.shrink(),
    ),
  );

  String _title(int i) {
    final h = _panes[i].host;
    final n = _panes[i].selected.length;
    final base = h == null ? 'Pane ${i + 1}' : _name(h);
    return n > 0 ? '$base ($n)' : base;
  }

  Widget? _selectionBar() {
    final a = _panes[_active];
    if (a.selected.isEmpty) return null;
    final b = context.b;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: b.surf,
        border: Border(top: BorderSide(color: b.line)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s12,
            vertical: AppSpace.s8,
          ),
          child: Row(
            children: [
              Flexible(child: Text('${a.selected.length} selected')),
              TextButton(
                key: const Key('clearSelection'),
                onPressed: () => a.update(a.selected.clear),
                child: const Text('Clear'),
              ),
              const Spacer(),
              Flexible(
                child: FilledButton.icon(
                  key: const Key('transferToOther'),
                  onPressed: _canTransfer ? () => unawaited(_transfer()) : null,
                  icon: const Icon(Icons.send_rounded),
                  label: const Text(
                    'Transfer to other pane',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _paneView(int i) =>
      ListenableBuilder(listenable: _panes[i], builder: (_, _) => _paneBody(i));

  Widget _paneBody(int i) {
    final pane = _panes[i];
    final b = context.b;
    final text = Theme.of(context).textTheme;
    return Column(
      key: Key('pane$i'),
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: b.surf,
            border: Border(bottom: BorderSide(color: b.line)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSize.hit + 8),
            child: Row(
              children: [
                IconButton(
                  key: Key('up$i'),
                  tooltip: 'Parent folder',
                  icon: const Icon(Icons.arrow_upward_rounded),
                  onPressed: pane.client == null || pane.path == '/'
                      ? null
                      : () => unawaited(_load(i, parentRemote(pane.path))),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        pane.host == null ? 'Choose a host' : pane.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium!.copyWith(
                          color: b.fg,
                          fontFamily: AppFont.mono,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (pane.host != null)
                        Text(
                          _name(pane.host!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall!.copyWith(color: b.fg3Text),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  key: Key('paneHost$i'),
                  onPressed: () => unawaited(_chooseHost(i)),
                  child: Text(pane.host == null ? 'Host' : 'Change'),
                ),
                const SizedBox(width: AppSpace.s4),
              ],
            ),
          ),
        ),
        Expanded(child: _list(i, pane)),
      ],
    );
  }

  Widget _list(int i, _Pane pane) {
    if (pane.client == null) {
      return const BEmptyState(
        icon: Icons.dns_rounded,
        title: 'Pick a host for this pane',
        text: 'Use the Host button above to choose a server.',
      );
    }
    if (pane.error != null) {
      return BEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Could not open this folder',
        text: pane.error!,
        actionLabel: 'Retry',
        onAction: () => unawaited(_load(i, pane.path)),
      );
    }
    if (pane.entries.isEmpty && pane.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (pane.entries.isEmpty) {
      return const BEmptyState(
        icon: Icons.folder_open_rounded,
        title: 'Empty folder',
        text: 'There are no files here.',
      );
    }
    final b = context.b;
    final extent = MediaQuery.textScalerOf(context).scale(_rowHeight);
    final list = ListView.builder(
      key: PageStorageKey<String>('paneList$i'),
      itemExtent: extent,
      itemCount: pane.entries.length,
      itemBuilder: (_, n) {
        final e = pane.entries[n];
        final sel = pane.selected.contains(e.name);
        return BRow(
          key: Key('entry$i-${e.name}'),
          selected: sel,
          selectable: true,
          mono: true,
          leading: Icon(
            e.isDirectory
                ? Icons.folder_outlined
                : Icons.insert_drive_file_rounded,
            color: e.isDirectory ? b.accentText : null,
          ),
          title: e.name,
          padding: const EdgeInsets.only(left: AppSpace.screen, right: 6),
          onTap: e.isDirectory
              ? () => unawaited(_load(i, joinRemote(pane.path, e.name)))
              : () => _toggle(pane, e),
          onLongPress: () => _toggle(pane, e),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!e.isDirectory)
                Text(
                  _size(e.size),
                  style: TextStyle(
                    fontFamily: AppFont.mono,
                    fontSize: 11,
                    color: b.fg3Text,
                  ),
                ),
              ExcludeSemantics(
                child: Checkbox(
                  key: Key('sel$i-${e.name}'),
                  value: sel,
                  onChanged: (_) => _toggle(pane, e),
                ),
              ),
            ],
          ),
        );
      },
    );
    // Old rows stay while a reload runs; a thin bar shows the progress.
    if (!pane.loading) return list;
    return Stack(
      children: [
        list,
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: LinearProgressIndicator(minHeight: 2),
        ),
      ],
    );
  }
}

String _size(int b) {
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble();
  var k = 0;
  while (v >= 1024 && k < u.length - 1) {
    v /= 1024;
    k++;
  }
  return '${v.toStringAsFixed(k == 0 ? 0 : 1)} ${u[k]}';
}
