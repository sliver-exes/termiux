import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';
import 'package:termiux/ui/widgets/b_button.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/ui/widgets/b_sheet.dart';
import 'package:termiux/ui/widgets/b_status_dot.dart';
import 'package:termiux/view/connect/connect_controller.dart';
import 'package:termiux/view/terminal/terminal_tabs_screen.dart';

/// Connects to [host] with the bottom-sheet stepper and, on success, opens
/// the terminal tab.
Future<void> startConnect(BuildContext context, Host host) async {
  if (host.id.isNotEmpty) {
    unawaited(
      AppSettingsRepository.instance
          .pushRecentHost(host.id)
          .catchError((Object _) {}),
    );
  }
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
  return showBSheet<AppSession?>(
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
        final b = context.b;
        final host = c.host;
        final name = host.label.isEmpty ? host.address : host.label;
        return PopScope(
          // There is a connect to unwind, so back never just pops: it cancels
          // the connect exactly like the Cancel button.
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _close();
          },
          child: BSheet(
            scrollable: false,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.screen,
                    AppSpace.s4,
                    AppSpace.screen,
                    AppSpace.screen + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(name, style: theme.textTheme.titleMedium),
                      Text(
                        '${host.username.isEmpty ? '' : '${host.username}@'}'
                        '${host.address}:${host.port}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: AppFont.mono,
                          color: b.fg3Text,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s12),
                      for (final s in ConnectStep.values)
                        _StepRow(step: s, state: c.steps[s]!, sftp: c.kind),
                      const SizedBox(height: AppSpace.s12),
                      if (c.prompt != null)
                        _PromptView(c: c, prompt: c.prompt!),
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
            ],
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
    final b = context.b;
    // Colour plus a text state, so the status is never colour only.
    final (Color dot, bool glow, String word, Color text) = switch (state) {
      StepStatus.pending => (b.fg3, false, 'waiting', b.fg3Text),
      StepStatus.active => (b.accent, true, 'working', b.fg),
      StepStatus.done => (b.p.ok, false, 'done', b.fg),
      StepStatus.failed => (b.p.bad, false, 'failed', b.p.bad),
    };
    return Padding(
      key: Key('connectStep_${step.name}_${state.name}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Center(child: BStatusDot(dot, glow: glow)),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Text(
              _stepLabel(step, sftp),
              style: TextStyle(color: text),
            ),
          ),
          Text(
            word,
            style: TextStyle(
              fontFamily: AppFont.mono,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: state == StepStatus.failed ? b.p.bad : b.fg3Text,
            ),
          ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BPanel(
          key: const Key('connectError'),
          tint: context.b.p.bad,
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Text(c.error!, style: TextStyle(color: context.b.p.bad)),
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
            BButton(
              key: const Key('connectStartOver'),
              label: 'Start over',
              onPressed: onRestart,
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
    final HostKeyPrompt p => _HostKeyView(key: ObjectKey(p), c: c, p: p),
    final SecretPrompt p => _SecretView(key: ObjectKey(p), c: c, p: p),
    final KbdIntPrompt p => _KbdView(key: ObjectKey(p), c: c, p: p),
  };
}

class _HostKeyView extends StatelessWidget {
  const _HostKeyView({super.key, required this.c, required this.p});
  final ConnectController c;
  final HostKeyPrompt p;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = context.b;
    final bad = b.p.bad;
    if (p.isMismatch) {
      return BPanel(
        key: const Key('hostKeyMismatch'),
        tint: bad,
        padding: const EdgeInsets.all(AppSpace.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: bad),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'HOST KEY HAS CHANGED',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: bad,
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
              style: TextStyle(color: bad),
            ),
            const SizedBox(height: 8),
            SelectableText(
              'Trusted: ${p.previous!.fingerprint}\n'
              'Offered: ${p.info.fingerprint}',
              style: const TextStyle(fontFamily: AppFont.mono, fontSize: 12),
            ),
            const SizedBox(height: 12),
            BButton(
              key: const Key('hostKeyBlock'),
              label: 'Block connection',
              onPressed: () => c.answerHostKey(false),
            ),
            TextButton(
              key: const Key('hostKeyReplace'),
              style: TextButton.styleFrom(foregroundColor: bad),
              onPressed: () async {
                final ok = await showBDialog<bool>(
                  context: context,
                  builder: (ctx) => BDialog(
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
                          backgroundColor: bad,
                          foregroundColor: b.bg,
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
    return BPanel(
      key: const Key('hostKeyFirstUse'),
      padding: const EdgeInsets.all(AppSpace.s12),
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
            style: const TextStyle(fontFamily: AppFont.mono, fontSize: 13),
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
              BButton(
                key: const Key('hostKeyTrust'),
                label: 'Trust',
                onPressed: () => c.answerHostKey(true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SecretView extends StatefulWidget {
  const _SecretView({super.key, required this.c, required this.p});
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
              tooltip: _hide
                  ? (isPass ? 'Show password' : 'Show passphrase')
                  : (isPass ? 'Hide password' : 'Hide passphrase'),
              icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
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
            BButton(
              key: const Key('secretSubmit'),
              label: 'Continue',
              onPressed: () => widget.c.answerSecret(_text.text),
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
            BButton(
              key: const Key('kbdSubmit'),
              label: 'Continue',
              onPressed: () =>
                  widget.c.answerKbd([for (final f in _fields) f.text]),
            ),
          ],
        ),
      ],
    );
  }
}
