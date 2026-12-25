import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/rust_ssh_connector.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';
import 'package:termiux/ui/widgets/b_progress.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';
import 'package:termiux/view/transfer/relay.dart';
import 'package:termiux/view/transfer/transfers.dart';

/// Opens the server-to-server transfer screen.
Future<void> openServerToServerTransfer(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const TransferScreen()));

/// Gives a connected SFTP session for a host (runs the connect flow).
typedef HostConnector = Future<AppSession?> Function(BuildContext, Host);

/// The destination host key as OpenSSH text (`ssh-ed25519 AAAA...`), when the
/// connection knows it.
abstract interface class HostKeyOpenssh {
  String? get hostPublicKeyOpenssh;
}

String? openSshHostKey(SshConnection c) {
  if (c is RustSshConnection) return c.hostPublicKeyOpenssh;
  if (c is HostKeyOpenssh) return (c as HostKeyOpenssh).hostPublicKeyOpenssh;
  return null;
}

enum _Phase { form, running, result }

enum _Outcome { success, failed, cancelled, unreachable }

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key, this.hosts, this.connect, this.controller});

  /// Hosts to choose from; defaults to the vault's hosts.
  final List<Host>? hosts;

  /// Connects to a host over SFTP; defaults to the connect sheet.
  final HostConnector? connect;

  /// Where a started copy is recorded; defaults to the app-wide list.
  final TransfersController? controller;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  Host? _srcHost;
  Host? _dstHost;
  final _srcPath = TextEditingController();
  final _dstPath = TextEditingController();
  final _dstAddr = TextEditingController();
  AppSession? _src;
  AppSession? _dst;

  _Phase _phase = _Phase.form;
  _Outcome? _outcome;
  String? _message;
  bool _cleanupOk = true;
  bool _viaRelay = false;
  // The running view repaints through these; only the bar and the text
  // listen, so a progress tick never rebuilds the screen.
  final ValueNotifier<double> _fraction = ValueNotifier(0);
  final ValueNotifier<String> _progressText = ValueNotifier('');
  bool _indeterminate = true;
  TransferRecord? _record;
  TransferCancel _relayCancel = TransferCancel();
  Map<String, String> _errors = const {};

  List<Host> get _hosts => widget.hosts ?? Services.instance.hosts.list();

  TransfersController get _transfers =>
      widget.controller ?? TransfersController.instance;

  HostConnector get _connect =>
      widget.connect ?? (ctx, h) => connectSession(ctx, h, SessionKind.sftp);

  @override
  void dispose() {
    // A direct copy runs on the source host and is not stopped from here; it
    // stays in the Transfers list.
    _record?.removeListener(_syncRecord);
    // A relay runs in this screen: leaving it stops the copy.
    if (_viaRelay && _phase == _Phase.running) _relayCancel.cancel();
    _fraction.dispose();
    _progressText.dispose();
    _srcPath.dispose();
    _dstPath.dispose();
    _dstAddr.dispose();
    super.dispose();
  }

  Map<String, String> _validate() {
    final e = <String, String>{};
    if (_srcHost == null) e['srcHost'] = 'Choose a source host';
    if (_dstHost == null) e['dstHost'] = 'Choose a destination host';
    if (_srcPath.text.trim().isEmpty) e['srcPath'] = 'Enter the source path';
    if (_dstPath.text.trim().isEmpty) {
      e['dstPath'] = 'Enter the destination folder';
    }
    if (_srcHost != null &&
        _dstHost != null &&
        _srcHost!.id == _dstHost!.id &&
        _srcPath.text.trim() == _dstPath.text.trim()) {
      e['dstPath'] = 'Source and destination are the same';
    }
    return e;
  }

  Future<AppSession?> _ensure(bool source) async {
    final host = source ? _srcHost! : _dstHost!;
    var s = source ? _src : _dst;
    if (s != null && s.isLive) return s;
    s = await _connect(context, host);
    if (source) {
      _src = s;
    } else {
      _dst = s;
    }
    return s;
  }

  Future<void> _browse(bool source) async {
    final host = source ? _srcHost : _dstHost;
    if (host == null) {
      setState(
        () => _errors = {
          ..._errors,
          source ? 'srcHost' : 'dstHost': 'Choose a host first',
        },
      );
      return;
    }
    final s = await _ensure(source);
    if (s?.sftp == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => SftpScreen(
          title: source ? 'Pick source' : 'Pick destination folder',
          client: s!.sftp!,
          onPick: (path) {
            (source ? _srcPath : _dstPath).text = path;
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }

  Future<void> _start() async {
    final errs = _validate();
    setState(() => _errors = errs);
    if (errs.isNotEmpty) return;
    setState(() {
      _phase = _Phase.running;
      _viaRelay = false;
      _indeterminate = true;
    });
    _fraction.value = 0;
    _progressText.value = 'Connecting to both servers';
    final src = await _ensure(true);
    final dst = src == null || !mounted ? null : await _ensure(false);
    if (src == null || dst == null || !mounted) {
      if (mounted) {
        _finish(_Outcome.cancelled, 'Could not connect to both hosts.');
      }
      return;
    }
    final conn = src.connection;
    if (conn is! SshRemoteOps) {
      _finish(
        _Outcome.unreachable,
        'This connection cannot run a direct transfer.',
      );
      return;
    }
    final hostKey = dst.connection == null
        ? null
        : openSshHostKey(dst.connection!);
    if (hostKey == null) {
      _finish(
        _Outcome.unreachable,
        'The destination host key is not known to this connection.',
      );
      return;
    }
    final addr = _dstAddr.text.trim().isEmpty
        ? _dstHost!.address
        : _dstAddr.text.trim();
    final creds = Services.instance.credentials.resolve(_dstHost!);
    try {
      final ops = conn as SshRemoteOps;
      final srcPath = _srcPath.text.trim();
      final dstPath = _dstPath.text.trim();
      final job = await ops.startDetachedTransfer(
        dest: TransferDestination(
          host: addr,
          port: _dstHost!.port,
          username: creds.username,
          hostKeyOpenssh: hostKey,
        ),
        destination: dst.connection,
        sourcePaths: [srcPath],
        destPath: dstPath,
      );
      final record = TransferRecord(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        srcHostId: _srcHost!.id,
        srcLabel: _hostName(_srcHost!),
        dstHostId: _dstHost!.id,
        dstLabel: _hostName(_dstHost!),
        dstAddress: addr,
        paths: [srcPath],
        destPath: dstPath,
        job: job,
        startedAt: DateTime.now(),
      );
      _record = record;
      if (mounted) record.addListener(_syncRecord);
      await _transfers.add(record, source: ops, destination: dst.connection);
      _syncRecord();
    } on TransferDestUnreachable catch (e) {
      _finish(_Outcome.unreachable, e.message);
    } on Object catch (e) {
      _finish(_Outcome.failed, '$e');
    }
  }

  String _hostName(Host h) => h.label.isEmpty ? h.address : h.label;

  /// Mirrors the polled record of the running copy into this screen.
  void _syncRecord() {
    final r = _record;
    if (r == null || !mounted || _phase != _Phase.running || _viaRelay) return;
    switch (r.status) {
      case TransferStatus.running:
        _setProgress(
          r.percent == 0 ? null : r.percent / 100,
          !_transfers.isWatched(r) && r.message.isNotEmpty
              ? r.message
              : r.statusText,
        );
      case TransferStatus.done:
        _cleanupOk = r.cleanupOk;
        _stopSync();
        _finish(_Outcome.success, 'Copied with ${r.job.tool}.');
      case TransferStatus.cancelled:
        _cleanupOk = r.cleanupOk;
        _stopSync();
        _finish(_Outcome.cancelled, 'Transfer cancelled.');
      case TransferStatus.failed:
      case TransferStatus.died:
        _cleanupOk = r.cleanupOk;
        _stopSync();
        _finish(_Outcome.failed, r.message);
    }
  }

  /// Updates the bar and its text; the screen rebuilds only when the bar
  /// switches between indeterminate and determinate.
  void _setProgress(double? fraction, String text) {
    _progressText.value = text;
    _fraction.value = fraction ?? 0;
    final indeterminate = fraction == null;
    if (indeterminate != _indeterminate) {
      setState(() => _indeterminate = indeterminate);
    }
  }

  void _stopSync() {
    _record?.removeListener(_syncRecord);
    _record = null;
  }

  void _finish(_Outcome o, String msg) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.result;
      _outcome = o;
      _message = msg;
    });
  }

  void _cancel() {
    if (_viaRelay) {
      _relayCancel.cancel();
    } else if (_record != null) {
      unawaited(_transfers.cancel(_record!));
    }
  }

  Future<void> _relay() async {
    final src = _src?.sftp;
    final dst = _dst?.sftp;
    if (src == null || dst == null) return;
    // A cancelled token stays cancelled: every attempt gets its own.
    _relayCancel = TransferCancel();
    _fraction.value = 0;
    _progressText.value = 'Relaying through this phone';
    setState(() {
      _phase = _Phase.running;
      _viaRelay = true;
      _indeterminate = false;
    });
    final clock = Stopwatch()..start();
    var lastTick = -1000;
    try {
      await relayCopy(
        src: src,
        from: _srcPath.text.trim(),
        dst: dst,
        to: joinRemote(
          _dstPath.text.trim(),
          _srcPath.text
                  .trim()
                  .split('/')
                  .where((s) => s.isNotEmpty)
                  .lastOrNull ??
              'copy',
        ),
        cancel: _relayCancel,
        onProgress: (done, total) {
          if (!mounted) return;
          // At most four updates a second; a finished file always shows.
          final now = clock.elapsedMilliseconds;
          if (now - lastTick < 250 && done < total) return;
          lastTick = now;
          _setProgress(
            total == 0 ? null : done / total,
            '${_mb(done)} of ${_mb(total)}',
          );
        },
      );
      _finish(_Outcome.success, 'Copied through this phone.');
    } on RelayCancelled {
      _finish(_Outcome.cancelled, 'Transfer cancelled.');
    } on Object catch (e) {
      _finish(_Outcome.failed, '$e');
    }
  }

  void _again() => setState(() {
    _phase = _Phase.form;
    _outcome = null;
    _cleanupOk = true;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Server to server')),
    body: switch (_phase) {
      _Phase.form => _form(context),
      _Phase.running => _running(context),
      _Phase.result => _resultView(context),
    },
  );

  Widget _hostPicker(bool source) {
    final hosts = _hosts;
    final value = source ? _srcHost : _dstHost;
    final err = _errors[source ? 'srcHost' : 'dstHost'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<Host>(
          key: Key(source ? 'srcHost' : 'dstHost'),
          initialValue: hosts.where((h) => h.id == value?.id).firstOrNull,
          decoration: InputDecoration(
            labelText: source ? 'Source host' : 'Destination host',
          ),
          items: [
            for (final h in hosts)
              DropdownMenuItem(
                value: h,
                child: Text(h.label.isEmpty ? h.address : h.label),
              ),
          ],
          onChanged: (h) => setState(() {
            if (source) {
              _srcHost = h;
              _src = null;
            } else {
              _dstHost = h;
              _dst = null;
            }
          }),
        ),
        if (err != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Text(
              err,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _pathField(bool source) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: TextField(
          key: Key(source ? 'srcPath' : 'dstPath'),
          controller: source ? _srcPath : _dstPath,
          decoration: InputDecoration(
            labelText: source
                ? 'Source path (file or folder)'
                : 'Destination folder',
            errorText: _errors[source ? 'srcPath' : 'dstPath'],
          ),
        ),
      ),
      const SizedBox(width: 8),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: BButton(
          key: Key(source ? 'browseSrc' : 'browseDst'),
          primary: false,
          onPressed: () => unawaited(_browse(source)),
          label: 'Browse',
        ),
      ),
    ],
  );

  Widget _form(BuildContext context) {
    final b = context.b;
    return ListView(
      padding: const EdgeInsets.all(AppSpace.screen),
      children: [
        BPanel(
          key: const Key('directNotice'),
          tint: b.accentText,
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Row(
            children: [
              Icon(Icons.swap_horiz_rounded, color: b.accentText),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Data goes directly from source to destination; nothing passes through this phone.',
                  style: TextStyle(color: b.accentText),
                ),
              ),
            ],
          ),
        ),
        const BSectionHeader('Source'),
        const SizedBox(height: 8),
        _hostPicker(true),
        const SizedBox(height: 8),
        _pathField(true),
        const BSectionHeader('Destination'),
        const SizedBox(height: 8),
        _hostPicker(false),
        const SizedBox(height: 8),
        _pathField(false),
        const SizedBox(height: 8),
        TextField(
          key: const Key('dstAddr'),
          controller: _dstAddr,
          decoration: const InputDecoration(
            labelText: 'Destination address as the source sees it (optional)',
            helperText: 'Leave empty to use the destination host address.',
          ),
        ),
        const SizedBox(height: 24),
        BButton(
          key: const Key('startTransfer'),
          onPressed: () => unawaited(_start()),
          icon: Icons.play_arrow_rounded,
          label: 'Start transfer',
        ),
      ],
    );
  }

  Widget _running(BuildContext context) => PopScope(
    // A phone relay stops when the screen goes, so ask first. A direct copy
    // runs on the server and may be left.
    canPop: !_viaRelay,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_confirmLeaveRelay());
    },
    child: LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _viaRelay
                        ? 'Relaying through this phone'
                        : 'Direct copy in progress',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  if (_indeterminate)
                    const BProgress.indeterminate(
                      key: Key('transferProgress'),
                      label: 'Transfer progress',
                    )
                  else
                    BProgress(
                      key: const Key('transferProgress'),
                      listenable: _fraction,
                      label: 'Transfer progress',
                    ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<String>(
                    valueListenable: _progressText,
                    builder: (_, text, _) =>
                        Text(text, key: const Key('progressText')),
                  ),
                  if (!_viaRelay) ...[
                    const SizedBox(height: 8),
                    Text(
                      'The copy runs on the source server. You can leave this screen; '
                      'it stays in Transfers.',
                      key: const Key('backgroundHint'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 24),
                  BButton(
                    key: const Key('cancelTransfer'),
                    primary: false,
                    onPressed: _cancel,
                    label: 'Cancel',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _confirmLeaveRelay() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop the relay?'),
        content: const Text(
          'The copy runs through this phone and stops if you leave.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep copying'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Stop and leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  Widget _resultView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final o = _outcome!;
    final ok = o == _Outcome.success;
    final bad = o == _Outcome.failed || o == _Outcome.unreachable;
    final direct = !_viaRelay;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          ok
              ? Icons.check_circle_rounded
              : o == _Outcome.cancelled
              ? Icons.cancel_outlined
              : Icons.error_outline_rounded,
          size: 56,
          color: ok ? scheme.primary : (bad ? scheme.error : scheme.outline),
        ),
        const SizedBox(height: 12),
        Text(
          switch (o) {
            _Outcome.success => 'Transfer complete',
            _Outcome.cancelled => 'Transfer cancelled',
            _Outcome.unreachable => 'Direct transfer not possible',
            _Outcome.failed => 'Transfer failed',
          },
          key: const Key('resultTitle'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(_message ?? '', textAlign: TextAlign.center),
        if (direct && o != _Outcome.unreachable) ...[
          const SizedBox(height: 16),
          Row(
            key: const Key('cleanupLine'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _cleanupOk
                    ? Icons.key_off_rounded
                    : Icons.warning_amber_rounded,
                size: 18,
                color: _cleanupOk ? scheme.primary : scheme.error,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _cleanupOk
                      ? 'Temporary key removed'
                      : 'Cleanup incomplete: check the destination authorized_keys',
                ),
              ),
            ],
          ),
        ],
        if (o == _Outcome.unreachable) ...[
          const SizedBox(height: 16),
          BPanel(
            key: const Key('relayWarning'),
            tint: context.b.p.warn,
            padding: const EdgeInsets.all(AppSpace.s12),
            child: Text(
              'You can relay the copy through this phone instead. Every byte '
              'is downloaded and uploaded by the phone, which uses mobile data '
              'if you are not on Wi-Fi and is much slower.',
              style: TextStyle(color: context.b.p.warn),
            ),
          ),
          const SizedBox(height: 12),
          BButton(
            key: const Key('relayButton'),
            label: 'Relay through this phone',
            onPressed: () => unawaited(_relay()),
          ),
        ],
        const SizedBox(height: 16),
        BButton(
          key: const Key('transferDone'),
          primary: false,
          onPressed: ok ? () => Navigator.of(context).pop() : _again,
          label: ok ? 'Done' : 'Try again',
        ),
      ],
    );
  }
}

String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';
