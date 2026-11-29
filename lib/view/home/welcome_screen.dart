import 'package:flutter/material.dart';

import 'package:termiux/core/ui/termius_theme.dart';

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

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xff050b19);
    const navy2 = Color(0xff12253e);
    return Scaffold(
      backgroundColor: navy,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [navy, navy2],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    const Spacer(),
                    Container(
                      width: 128,
                      height: 128,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(34),
                        color: Tx.darkGrey2,
                        boxShadow: [
                          BoxShadow(
                            color: Tx.blue.withValues(alpha: 0.35),
                            blurRadius: 60,
                            spreadRadius: 6,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.terminal_rounded,
                        color: Tx.blueLight,
                        size: 64,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      _step == 0 ? 'Your servers, one tap away' : 'Start local',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _step == 0
                          ? 'SSH, SFTP and file transfer between servers, '
                                'with everything stored encrypted on this device.'
                          : 'Termiux works fully offline and needs no account. '
                                'You can sync your vault through any rclone '
                                'remote at any time.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Tx.darkGrey7, fontSize: 15),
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
                          onPressed: () => widget.onDone(openSync: false),
                          child: const Text('Continue without sync'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        key: const Key('setUpSync'),
                        onPressed: () => widget.onDone(openSync: true),
                        child: const Text('Set up sync with rclone'),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
