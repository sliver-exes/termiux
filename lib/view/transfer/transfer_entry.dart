import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/ssh/remote_ops.dart';
import 'package:termiux/ssh/rust_ssh_connector.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/view/connect/connect_flow.dart';
import 'package:termiux/view/sftp/sftp_ops.dart';
import 'package:termiux/view/sftp/sftp_screen.dart';
import 'package:termiux/view/transfer/relay.dart';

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
  const TransferScreen({super.key, this.hosts, this.connect});

  /// Hosts to choose from; defaults to the vault's hosts.
  final List<Host>? hosts;

  /// Connects to a host over SFTP; defaults to the connect sheet.
  final HostConnector? connect;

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
  ServerTransferResult? _result;
  bool _viaRelay = false;
  double? _fraction;
  String _progressText = '';
  ServerTransfer? _transfer;
  final TransferCancel _relayCancel = TransferCancel();
  Map<String, String> _errors = const {};

  List<Host> get _hosts => widget.hosts ?? Services.instance.hosts.list();

  HostConnector get _connect =>
      widget.connect ?? (ctx, h) => connectSession(ctx, h, SessionKind.sftp);

  @override
  void dispose() {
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
      _fraction = null;
      _progressText = 'Connecting to both servers';
    });
    final src = await _ensure(true);
    final dst = src == null ? null : await _ensure(false);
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
      final t = (conn as SshRemoteOps).transferTo(
        dest: TransferDestination(
          host: addr,
          port: _dstHost!.port,
          username: creds.username,
          hostKeyOpenssh: hostKey,
        ),
        destination: dst.connection,
        sourcePath: _srcPath.text.trim(),
        destPath: _dstPath.text.trim(),
      );
      _transfer = t;
      final sub = t.progress.listen((p) {
        if (!mounted) return;
        setState(() {
          _fraction = p.percent / 100;
          _progressText = '${p.percent}%  ·  ${p.rate}  ·  ETA ${p.eta}';
        });
      });
      try {
        final r = await t.result;
        _result = r;
        _finish(_Outcome.success, 'Copied with ${r.tool}.');
      } finally {
        await sub.cancel();
      }
    } on TransferDestUnreachable catch (e) {
      _finish(_Outcome.unreachable, e.message);
    } on TransferCancelled {
      _finish(_Outcome.cancelled, 'Transfer cancelled.');
    } on Object catch (e) {
      _finish(_Outcome.failed, '$e');
    } finally {
      _transfer = null;
    }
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
    } else {
      _transfer?.cancel();
    }
  }

  Future<void> _relay() async {
    final src = _src?.sftp;
    final dst = _dst?.sftp;
    if (src == null || dst == null) return;
    setState(() {
      _phase = _Phase.running;
      _viaRelay = true;
      _fraction = 0;
      _progressText = 'Relaying through this phone';
    });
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
          setState(() {
            _fraction = total == 0 ? null : done / total;
            _progressText = '${_mb(done)} of ${_mb(total)}';
          });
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
    _result = null;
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
        child: OutlinedButton(
          key: Key(source ? 'browseSrc' : 'browseDst'),
          onPressed: () => unawaited(_browse(source)),
          child: const Text('Browse'),
        ),
      ),
    ],
  );

  Widget _form(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          key: const Key('directNotice'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.swap_horiz, color: scheme.onSecondaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Data goes directly from source to destination; nothing passes through this phone.',
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('Source', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _hostPicker(true),
        const SizedBox(height: 8),
        _pathField(true),
        const SizedBox(height: 20),
        Text('Destination', style: Theme.of(context).textTheme.titleSmall),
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
        FilledButton.icon(
          key: const Key('startTransfer'),
          onPressed: () => unawaited(_start()),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Start transfer'),
        ),
      ],
    );
  }

  Widget _running(BuildContext context) => Center(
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
          LinearProgressIndicator(
            key: const Key('transferProgress'),
            value: _fraction,
          ),
          const SizedBox(height: 8),
          Text(_progressText, key: const Key('progressText')),
          const SizedBox(height: 24),
          OutlinedButton(
            key: const Key('cancelTransfer'),
            onPressed: _cancel,
            child: const Text('Cancel'),
          ),
        ],
      ),
    ),
  );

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
              ? Icons.check_circle
              : o == _Outcome.cancelled
              ? Icons.cancel_outlined
              : Icons.error_outline,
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
                (_result?.cleanupOk ?? true)
                    ? Icons.key_off
                    : Icons.warning_amber,
                size: 18,
                color: (_result?.cleanupOk ?? true)
                    ? scheme.primary
                    : scheme.error,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  (_result?.cleanupOk ?? true)
                      ? 'Temporary key removed'
                      : 'Cleanup incomplete: check the destination authorized_keys',
                ),
              ),
            ],
          ),
        ],
        if (o == _Outcome.unreachable) ...[
          const SizedBox(height: 16),
          Container(
            key: const Key('relayWarning'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'You can relay the copy through this phone instead. Every byte '
              'is downloaded and uploaded by the phone, which uses mobile data '
              'if you are not on Wi-Fi and is much slower.',
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('relayButton'),
            onPressed: () => unawaited(_relay()),
            child: const Text('Relay through this phone'),
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton(
          key: const Key('transferDone'),
          onPressed: ok ? () => Navigator.of(context).pop() : _again,
          child: Text(ok ? 'Done' : 'Back'),
        ),
      ],
    );
  }
}

String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';
