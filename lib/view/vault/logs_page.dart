import 'package:flutter/material.dart';

import 'package:termiux/core/ui/tx_widgets.dart';

/// Connection logs (Vault > Logs). Session logging is not implemented yet,
/// so this is the empty state only.
class LogsPage extends StatelessWidget {
  const LogsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Logs')),
    body: const EmptyState(
      icon: Icons.history_rounded,
      title: 'Logs will appear here',
      text:
          'Connection logs of your sessions are listed here once logging '
          'is available.',
    ),
  );
}
