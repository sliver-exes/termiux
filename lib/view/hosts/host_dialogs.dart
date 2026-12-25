import 'package:flutter/material.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/ssh/ssh_connector.dart';
import 'package:termiux/ui/widgets/b_dialog.dart';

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
  final ok = await showBDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => BDialog(
      scrollable: true,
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
                  final sure = await showBDialog<bool>(
                    context: context,
                    barrierDismissible: false,
                    builder: (ctx) => BDialog(
                      scrollable: true,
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
    return await showBDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => BDialog(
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
