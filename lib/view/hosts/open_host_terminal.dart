import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/terminal/terminal_screen.dart';
import 'package:termiux/terminal/terminal_session.dart';
import 'package:termiux/core/ui/tx_widgets.dart';

/// Opens the terminal screen for [host]: resolves credentials (asks for a
/// password when there is none), verifies the host key with
/// trust-on-first-use dialogs, connects through `Services.ssh` and opens a
/// shell.
void openHostTerminal(BuildContext context, Host host) {
  final services = Services.instance;

  Future<TerminalSession> open(int cols, int rows) async {
    var creds = services.credentials.resolve(host);
    if (creds.password == null && creds.privateKeyPem == null) {
      final typed = await _askPassword(context, host);
      if (typed == null) {
        throw const SshException('Cancelled');
      }
      creds = services.credentials.resolve(host, passwordOverride: typed);
    }
    final verifier = TofuHostKeyVerifier(
      services.knownHosts,
      (info, previous) => askHostKeyDialog(context, info, previous),
    );
    final connection = await services.ssh.connect(
      SshTarget(host: host.address, port: host.port, keepAlive: host.keepAlive),
      creds,
      verifyHostKey: verifier.call,
      keyboardInteractive: (name, instructions, questions) =>
          askKeyboardInteractiveDialog(context, name, instructions, questions),
    );
    return connection.openShell(cols: cols, rows: rows);
  }

  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TerminalScreen(
        title: host.label.isEmpty ? host.address : host.label,
        open: open,
      ),
    ),
  );
}

Future<String?> _askPassword(BuildContext context, Host host) async {
  final controller = TextEditingController();
  try {
    return await showTxDialog<String>(
      context: context,
      builder: (context) => TxDialog(
        title: Text('Password for ${host.username}@${host.address}'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Password'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}

@visibleForTesting
Future<bool> askHostKeyDialog(
  BuildContext context,
  HostKeyInfo info,
  KnownHost? previous,
) async {
  final changed = previous != null;
  final body = changed
      ? 'The key of ${info.hostPort} is different from the one you trusted '
            'before. This can mean someone is intercepting the connection.\n\n'
            'Old: ${previous.fingerprint}\nNew: ${info.fingerprint}'
      : '${info.hostPort}\n${info.keyType}: ${info.fingerprint}';
  final ok = await showTxDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => TxDialog(
      title: Text(changed ? 'Host key CHANGED' : 'New host'),
      content: Text(
        changed
            ? '$body\n\nThe connection is blocked.'
            : '$body\n\nTrust this key?',
      ),
      actions: changed
          ? [
              TextButton(
                key: const Key('replaceKey'),
                onPressed: () async {
                  final sure = await showTxDialog<bool>(
                    context: context,
                    barrierDismissible: false,
                    builder: (ctx) => TxDialog(
                      title: const Text('Replace the trusted key?'),
                      content: const Text(
                        'Only do this if you know why the server key changed.',
                      ),
                      actions: [
                        FilledButton(
                          key: const Key('replaceCancel'),
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          key: const Key('replaceConfirm'),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Replace key'),
                        ),
                      ],
                    ),
                  );
                  if (sure == true && context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
                child: const Text('Replace key'),
              ),
              FilledButton(
                key: const Key('blockConnection'),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Block connection'),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Reject'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Trust'),
              ),
            ],
    ),
  );
  return ok ?? false;
}

/// Legacy-path dialog for one keyboard-interactive round. Non-echo questions
/// are obscured. Returns the answers, or null when cancelled.
@visibleForTesting
Future<List<String>?> askKeyboardInteractiveDialog(
  BuildContext context,
  String name,
  String instructions,
  List<KbdQuestion> questions,
) async {
  final fields = [for (final _ in questions) TextEditingController()];
  try {
    return await showTxDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => TxDialog(
        title: Text(name.isEmpty ? 'Authentication' : name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (instructions.isNotEmpty) Text(instructions),
              for (var i = 0; i < questions.length; i++)
                TextField(
                  key: Key('kbdDialogField_$i'),
                  controller: fields[i],
                  obscureText: !questions[i].echo,
                  autofocus: i == 0,
                  decoration: InputDecoration(labelText: questions[i].text),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('kbdDialogCancel'),
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('kbdDialogSubmit'),
            onPressed: () =>
                Navigator.pop(context, [for (final f in fields) f.text]),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  } finally {
    // Disposed after the dialog's exit animation to avoid use-after-dispose.
    Future<void>.delayed(const Duration(seconds: 1), () {
      for (final f in fields) {
        f.dispose();
      }
    });
  }
}
