import 'package:flutter/material.dart';

import 'package:termiux/core/ui/tx_widgets.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/tokens.dart';

/// First-run screen. Termiux is local-first: nothing needs an account, and
/// sync (through rclone) is optional and set up later under Settings.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onDone});

  /// Called when the person continues; [openSync] is true for "Set up sync".
  final void Function({required bool openSync}) onDone;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  var _step = 0;

  /// One short sheet before sync setup: the vault passphrase cannot be
  /// recovered by anyone.
  Future<void> _syncInfo() async {
    final go = await showTxSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Before you set up sync',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Your vault is encrypted with a passphrase you choose. '
              'It cannot be recovered: if you forget it, nobody, including '
              'us, can read your synced vault. Keep it somewhere safe.',
              key: Key('syncPassphraseNote'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('syncInfoContinue'),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Continue'),
              ),
            ),
          ],
        ),
      ),
    );
    if (go == true && mounted) {
      widget.onDone(openSync: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: b.bg,
      body: DecoratedBox(
        decoration: const BoxDecoration(),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: LayoutBuilder(
                // Portrait is unchanged; short or large-text screens scroll.
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20.2, 0, 20.2, 33.5),
                        child: Column(
                          children: [
                            const SizedBox(height: 120),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: b.surf,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.panel,
                                ),
                                border: Border.all(color: b.line),
                              ),
                              child: SizedBox(
                                width: 96,
                                height: 96,
                                child: Icon(
                                  Icons.terminal_rounded,
                                  color: b.accent,
                                  size: 48,
                                ),
                              ),
                            ),
                            const SizedBox(height: 40.9),
                            Text(
                              _step == 0 ? 'SSH made simple' : 'Start local',
                              textAlign: TextAlign.center,
                              style: text.headlineMedium?.copyWith(
                                color: b.fg,
                                fontSize: 32,
                              ),
                            ),
                            const SizedBox(height: 4.9),
                            Text(
                              _step == 0
                                  ? 'private, encrypted and fully offline'
                                  : 'Termiux works fully offline and needs no account. '
                                        'You can sync your vault through any rclone '
                                        'remote at any time.',
                              textAlign: TextAlign.center,
                              style: text.bodyMedium?.copyWith(
                                color: b.fg2,
                                fontSize: 16,
                                height: 1.4,
                              ),
                            ),
                            const Spacer(),
                            if (_step == 0)
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  key: const Key('getStarted'),
                                  onPressed: () => setState(() => _step = 1),
                                  child: const Text('Get started'),
                                ),
                              )
                            else ...[
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  key: const Key('continueLocal'),
                                  onPressed: () =>
                                      widget.onDone(openSync: false),
                                  child: const Text('Continue without sync'),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                key: const Key('setUpSync'),
                                onPressed: _syncInfo,
                                child: const Text('Set up sync with rclone'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
