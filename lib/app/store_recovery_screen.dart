import 'dart:async';

import 'package:flutter/material.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/data/store/record_store.dart';
import 'package:termiux/ui/widgets/b_empty_state.dart';

/// What the person chose when the vault key is missing.
enum StoreRecovery {
  /// Set the unreadable file aside, start empty and open the restore list.
  restore,

  /// Set the unreadable file aside and start with an empty vault.
  startEmpty,
}

/// Shown instead of the app when [RecordStore.open] throws
/// [StoreKeyMissing]. Both choices keep the old file next to the new one
/// (renamed `.lost-<time>`), so nothing is deleted.
class StoreRecoveryScreen extends StatelessWidget {
  const StoreRecoveryScreen({super.key, required this.onChoose});
  final void Function(StoreRecovery choice) onChoose;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: BEmptyState(
          key: const Key('storeKeyMissing'),
          icon: Icons.key_off_rounded,
          title: 'Vault key missing',
          text:
              'Your data file is still here, but the key that opens it is '
              'gone from this device. Restore your hosts and keys from a '
              'backup, or start empty. The old file is kept either way.',
          actionLabel: 'Restore from backup',
          onAction: () => onChoose(StoreRecovery.restore),
          child: TextButton(
            key: const Key('startEmpty'),
            onPressed: () => onChoose(StoreRecovery.startEmpty),
            child: const Text('Start empty'),
          ),
        ),
      ),
    );
  }
}

/// Runs [StoreRecoveryScreen] as the whole app and completes with the choice.
/// The caller then starts the normal app with `runApp`.
Future<StoreRecovery> askStoreRecovery() {
  final done = Completer<StoreRecovery>();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Termiux',
      theme: buildTermiusTheme(brightness: Brightness.light),
      darkTheme: buildTermiusTheme(brightness: Brightness.dark),
      home: StoreRecoveryScreen(
        onChoose: (choice) {
          if (!done.isCompleted) {
            done.complete(choice);
          }
        },
      ),
    ),
  );
  return done.future;
}
