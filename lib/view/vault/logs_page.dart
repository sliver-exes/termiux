import 'package:flutter/material.dart';

import 'package:termiux/ui/widgets/b_empty_state.dart';

/// Connection logs (Vault > Logs). Session logging is not implemented yet,
/// so this is the empty state only.
class LogsPage extends StatelessWidget {
  const LogsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Logs')),
    body: const BEmptyState(
      icon: Icons.history_rounded,
      title: 'Logs will appear here',
      text:
          'Connection logs of your sessions are listed here once logging '
          'is available.',
    ),
  );
}
