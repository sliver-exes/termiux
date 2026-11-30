import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/view/connect/connect_controller.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

/// Connects to [host] with the bottom-sheet stepper and, on success, opens
/// the terminal tab.
Future<void> startConnect(BuildContext context, Host host) async {
  unawaited(
    AppSettingsRepository.instance
        .pushRecentHost(host.id)
        .catchError((Object _) {}),
  );
  final session = await connectSession(context, host, SessionKind.terminal);
  if (session != null && context.mounted) {
    await showTerminalTabs(context, session);
  }
}

/// Runs the connect flow for [kind] and returns the connected session, or
/// null when failed or cancelled. With [existing] the session is reconnected
/// in place.
Future<AppSession?> connectSession(
  BuildContext context,
  Host host,
  SessionKind kind, {
  AppSession? existing,
}) {
  final controller = ConnectController(
    host: host,
    kind: kind,
    existing: existing,
  );
  return showModalBottomSheet<AppSession?>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: true,
    builder: (_) => ConnectSheet(controller: controller),
  ).whenComplete(controller.dispose);
}

/// The stepper sheet. Starts the controller on first build.
class ConnectSheet extends StatefulWidget {
  const ConnectSheet({super.key, required this.controller});
  final ConnectController controller;

  @override
  State<ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<ConnectSheet> {
  ConnectController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    unawaited(_run(c.start));
  }

  Future<void> _run(Future<AppSession?> Function() go) async {
    final session = await go();
    if (session != null && mounted) {
      Navigator.of(context).pop(session);
    }
  }

  void _close() {
    c.cancel();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final theme = Theme.of(context);
        final host = c.host;
        final name = host.label.isEmpty ? host.address : host.label;
        return PopScope(
          canPop: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(name, style: theme.textTheme.titleLarge),
                  Text(
                    '${host.username.isEmpty ? '' : '${host.username}@'}'
                    '${host.address}:${host.port}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  for (final s in ConnectStep.values)
                    _StepRow(step: s, state: c.steps[s]!, sftp: c.kind),
                  const SizedBox(height: 12),
                  if (c.prompt != null) _PromptView(c: c, prompt: c.prompt!),
                  if (c.failed)
                    _FailureView(
                      c: c,
                      onRestart: () => _run(c.restart),
                      onClose: _close,
                    ),
                  if (!c.failed && c.prompt == null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const Key('connectCancel'),
                        onPressed: _close,
                        child: const Text('Cancel'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

String _stepLabel(ConnectStep s, SessionKind kind) => switch (s) {
  ConnectStep.resolving => 'Resolving',
  ConnectStep.connecting => 'Connecting',
  ConnectStep.hostKey => 'Verifying host key',
  ConnectStep.authenticating => 'Authenticating',
  ConnectStep.shell =>
    kind == SessionKind.sftp ? 'Opening SFTP' : 'Opening shell',
};

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.state, required this.sftp});
  final ConnectStep step;
  final StepStatus state;
  final SessionKind sftp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Widget icon, Color color) = switch (state) {
      StepStatus.pending => (
        Icon(Icons.radio_button_unchecked, size: 20, color: scheme.outline),
        scheme.outline,
      ),
      StepStatus.active => (
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        scheme.onSurface,
      ),
      StepStatus.done => (
        Icon(Icons.check_circle, size: 20, color: scheme.primary),
        scheme.onSurface,
      ),
      StepStatus.failed => (
        Icon(Icons.error, size: 20, color: scheme.error),
        scheme.error,
      ),
    };
    return Padding(
      key: Key('connectStep_${step.name}_${state.name}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 24, child: Center(child: icon)),
          const SizedBox(width: 12),
          Text(_stepLabel(step, sftp), style: TextStyle(color: color)),
        ],
      ),
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({
    required this.c,
    required this.onRestart,
    required this.onClose,
  });
  final ConnectController c;
  final VoidCallback onRestart;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('connectError'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            c.error!,
            style: TextStyle(color: scheme.onErrorContainer),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('connectClose'),
              onPressed: onClose,
              child: const Text('Close'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('connectStartOver'),
              onPressed: onRestart,
              child: const Text('Start over'),
            ),
          ],
        ),
      ],
    );
  }
}

class _PromptView extends StatelessWidget {
  const _PromptView({required this.c, required this.prompt});
  final ConnectController c;
  final ConnectPrompt prompt;

  @override
  Widget build(BuildContext context) => switch (prompt) {
    HostKeyPrompt p => _HostKeyView(c: c, p: p),
    SecretPrompt p => _SecretView(c: c, p: p),
    KbdIntPrompt p => _KbdView(key: ObjectKey(p), c: c, p: p),
  };
}

class _HostKeyView extends StatelessWidget {
  const _HostKeyView({required this.c, required this.p});
  final ConnectController c;
  final HostKeyPrompt p;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (p.isMismatch) {
      return Container(
        key: const Key('hostKeyMismatch'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.error, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: scheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'HOST KEY HAS CHANGED',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'The key of ${p.info.hostPort} is not the one you trusted '
              'before. Someone may be intercepting this connection, or the '
              'server was reinstalled. The connection is blocked.',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            const SizedBox(height: 8),
            SelectableText(
              'Trusted: ${p.previous!.fingerprint}\n'
              'Offered: ${p.info.fingerprint}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('hostKeyBlock'),
              onPressed: () => c.answerHostKey(false),
              child: const Text('Block connection'),
            ),
            TextButton(
              key: const Key('hostKeyReplace'),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Replace the trusted key?'),
                    content: const Text(
                      'Only do this if you know why the server key changed.',
                    ),
                    actions: [
                      TextButton(
                        key: const Key('replaceCancel'),
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        key: const Key('replaceConfirm'),
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Replace key'),
                      ),
                    ],
                  ),
                );
                if (ok == true) c.answerHostKey(true);
              },
              child: const Text('Replace key'),
            ),
          ],
        ),
      );
    }
    return Container(
      key: const Key('hostKeyFirstUse'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New host', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'This is the first connection to ${p.info.hostPort}. Check that '
            'the ${p.info.keyType} fingerprint matches your server before '
            'you trust it.',
          ),
          const SizedBox(height: 8),
          SelectableText(
            p.info.fingerprint,
            key: const Key('hostKeyFingerprint'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const Key('hostKeyCancel'),
                onPressed: () => c.answerHostKey(false),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('hostKeyTrust'),
                onPressed: () => c.answerHostKey(true),
                child: const Text('Trust'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SecretView extends StatefulWidget {
  const _SecretView({required this.c, required this.p});
  final ConnectController c;
  final SecretPrompt p;

  @override
  State<_SecretView> createState() => _SecretViewState();
}

class _SecretViewState extends State<_SecretView> {
  final _text = TextEditingController();
  bool _hide = true;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final isPass = p.kind == SecretKind.password;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('secretField'),
          controller: _text,
          obscureText: _hide,
          autofocus: true,
          decoration: InputDecoration(
            labelText: isPass ? 'Password' : 'Key passphrase',
            helperText: p.subject,
            errorText: p.wrong
                ? (isPass ? 'Wrong password, try again' : 'Wrong passphrase')
                : null,
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
          onSubmitted: (v) => widget.c.answerSecret(v),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('secretCancel'),
              onPressed: () => widget.c.answerSecret(null),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('secretSubmit'),
              onPressed: () => widget.c.answerSecret(_text.text),
              child: const Text('Continue'),
            ),
          ],
        ),
      ],
    );
  }
}

class _KbdView extends StatefulWidget {
  const _KbdView({super.key, required this.c, required this.p});
  final ConnectController c;
  final KbdIntPrompt p;

  @override
  State<_KbdView> createState() => _KbdViewState();
}

class _KbdViewState extends State<_KbdView> {
  late final List<TextEditingController> _fields = [
    for (final _ in widget.p.questions) TextEditingController(),
  ];

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.name.isNotEmpty)
          Text(p.name, style: Theme.of(context).textTheme.titleSmall),
        if (p.instructions.isNotEmpty) Text(p.instructions),
        for (var i = 0; i < p.questions.length; i++)
          TextField(
            key: Key('kbdField_$i'),
            controller: _fields[i],
            obscureText: !p.questions[i].echo,
            autofocus: i == 0,
            decoration: InputDecoration(labelText: p.questions[i].text),
          ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => widget.c.answerKbd(null),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('kbdSubmit'),
              onPressed: () =>
                  widget.c.answerKbd([for (final f in _fields) f.text]),
              child: const Text('Continue'),
            ),
          ],
        ),
      ],
    );
  }
}
