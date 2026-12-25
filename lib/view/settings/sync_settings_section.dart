import 'dart:async';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/sync/rclone_config_import.dart';
import 'package:termiux/sync/sync_engine.dart';
import 'package:termiux/sync/sync_file_picker.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/sync/vault_sync_engine.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/records/record_display.dart';
import 'package:termiux/view/settings/settings_widgets.dart';
import 'package:termiux/view/settings/sync_dialogs.dart';

String describeSyncAge(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Sync settings: remote, vault passphrase, sync now, backup. Deliberately
/// plain; the Termius-style UI comes later from the UX spec.
class SyncSettingsSection extends StatefulWidget {
  const SyncSettingsSection({super.key, this.engine, this.picker});

  /// Defaults to `Services.instance.sync`.
  final VaultSyncEngine? engine;
  final SyncFilePicker? picker;

  @override
  State<SyncSettingsSection> createState() => _SyncSettingsSectionState();
}

class _SyncSettingsSectionState extends State<SyncSettingsSection> {
  late final VaultSyncEngine? _engine = widget.engine ?? Services.instance.sync;
  late final SyncFilePicker _picker =
      widget.picker ?? const DefaultSyncFilePicker();
  StreamSubscription<SyncState>? _sub;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _shown = _engine?.state;
    _sub = _engine?.stateChanges.listen((next) {
      // Progress ticks that change nothing on screen skip the rebuild.
      if (mounted && _differs(_shown, next)) {
        setState(() => _shown = next);
      }
    });
  }

  SyncState? _shown;

  static bool _differs(SyncState? a, SyncState b) =>
      a == null ||
      a.phase != b.phase ||
      a.lastSyncAt != b.lastSyncAt ||
      a.error != b.error ||
      a.pending != b.pending ||
      a.needsPassphrase != b.needsPassphrase ||
      a.heldDeletes != b.heldDeletes ||
      a.heldBy.join(',') != b.heldBy.join(',');

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Runs [action] with the busy flag and turns failures into a snackbar.
  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    try {
      final done = await action();
      if (done != null && mounted) _toast(done);
    } on SyncException catch (e) {
      if (mounted) _toast(e.message);
    } on Object catch (e) {
      if (mounted) _toast('Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importConfig() => _run(() async {
    final path = await _picker.pickRcloneConf();
    if (path == null) return null;
    final remotes = await importRcloneConfig(
      runner: Services.instance.rclone,
      sourcePath: path,
    );
    return 'Imported ${remotes.length} remote(s)';
  });

  Future<void> _chooseRemote() async {
    final engine = _engine!;
    final List<String> remotes;
    try {
      remotes = await engine.remote.listRemotes();
    } on SyncException catch (e) {
      _toast(e.message);
      return;
    }
    if (!mounted) return;
    if (remotes.isEmpty) {
      _toast('No remotes. Import an rclone.conf first.');
      return;
    }
    final remote = await showChoiceDialog(
      context,
      title: 'Choose remote',
      choices: remotes,
    );
    if (remote == null || !mounted) return;
    final folder = await showFolderBrowser(
      context,
      rclone: engine.remote,
      remote: remote,
      start: engine.config?.remote == remote ? engine.config!.folder : '',
    );
    if (folder == null) return;
    await _run(() async {
      await engine.setConfig(SyncConfig(remote: remote, folder: folder));
      return 'Using $remote:$folder';
    });
  }

  Future<void> _create() async {
    final pass = await showNewPassphraseDialog(
      context,
      title: 'Create sync vault',
      confirmLabel: 'Create',
    );
    if (pass == null) return;
    await _run(() async {
      await _engine!.createVault(pass.next);
      return 'Vault created';
    });
  }

  Future<void> _join() async {
    final pass = await showPassphraseDialog(
      context,
      title: 'Join sync vault',
      confirmLabel: 'Join',
    );
    if (pass == null || pass.isEmpty) return;
    await _run(() async {
      await _engine!.joinVault(pass);
      return 'Joined the vault';
    });
  }

  Future<void> _change() async {
    final pass = await showNewPassphraseDialog(
      context,
      title: 'Change passphrase',
      confirmLabel: 'Change',
      askCurrent: true,
    );
    if (pass == null) return;
    await _run(() async {
      await _engine!.changePassphrase(pass.current!, pass.next);
      return 'Passphrase changed. Other devices must join again.';
    });
  }

  Future<void> _forget() async {
    final ok = await showConfirmDialog(
      context,
      title: "Forget this device's sync?",
      message:
          'Removes the sync key and settings from this device only. Local '
          'data and the remote copy stay.',
      confirmLabel: 'Forget',
    );
    if (!ok) return;
    await _run(() async {
      await _engine!.forget();
      return 'Sync removed from this device';
    });
  }

  Future<void> _syncNow() => _run(() async {
    final r = await _engine!.syncNow(full: true);
    return 'Synced: ${r.pulled} pulled, ${r.pushed} pushed';
  });

  Future<void> _applyHeld() => _run(() async {
    final n = await _engine!.applyHeld();
    return 'Applied $n deletion(s)';
  });

  Future<void> _keepMine() => _run(() async {
    final n = await _engine!.keepMine();
    return 'Kept $n item(s)';
  });

  @override
  Widget build(BuildContext context) {
    final engine = _engine;
    if (engine == null) {
      return const SizedBox.shrink();
    }
    final s = engine.state;
    final cfg = engine.config;
    final theme = Theme.of(context);
    final configured = engine.isConfigured;
    final statusText = switch (s.phase) {
      SyncPhase.disabled =>
        cfg == null ? 'Cloud sync off' : 'Remote chosen, no vault joined',
      SyncPhase.syncing => 'Syncing...',
      SyncPhase.error => 'Last sync failed',
      SyncPhase.idle =>
        s.lastSyncAt == null
            ? 'Not synced yet'
            : 'Synced ${describeSyncAge(s.lastSyncAt!, DateTime.now())}',
    };
    return Column(
      key: const Key('syncSection'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('Sync', style: theme.textTheme.titleMedium),
        ),
        BPanel(
          tint: s.phase == SyncPhase.error ? context.b.p.bad : null,
          child: ListTile(
            key: const Key('syncStatus'),
            leading: BLeadingIcon(switch (s.phase) {
              SyncPhase.error => Icons.sync_problem_rounded,
              SyncPhase.syncing => Icons.sync_rounded,
              SyncPhase.idle => Icons.cloud_done_rounded,
              SyncPhase.disabled => Icons.cloud_off_rounded,
            }),
            title: Text(statusText),
            subtitle: Text(
              [
                if (configured && s.pending > 0) '${s.pending} pending',
                ?s.error,
                if (s.needsPassphrase) 'Enter the new passphrase to join again',
              ].join('\n'),
            ),
            trailing: configured
                ? TextButton(
                    key: const Key('syncNow'),
                    onPressed: _busy || s.phase == SyncPhase.syncing
                        ? null
                        : _syncNow,
                    child: const Text('Sync now'),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),
        SettingsGroup(
          children: [
            ListTile(
              key: const Key('syncImportConfig'),
              leading: const BLeadingIcon(Icons.upload_file_rounded),
              title: const Text('Import rclone.conf'),
              subtitle: const Text('Copied to app-private storage'),
              enabled: !_busy,
              onTap: _importConfig,
            ),
            ListTile(
              key: const Key('syncRemote'),
              leading: const BLeadingIcon(Icons.cloud_rounded),
              title: const Text('Remote and folder'),
              subtitle: Text(cfg?.label ?? 'Not chosen'),
              trailing: const Icon(Icons.chevron_right_rounded),
              enabled: !_busy,
              onTap: _chooseRemote,
            ),
            if (cfg != null && !configured) ...[
              ListTile(
                key: const Key('syncCreate'),
                leading: const BLeadingIcon(Icons.vpn_key_rounded),
                title: const Text('Create vault (first device)'),
                enabled: !_busy,
                onTap: _create,
              ),
              ListTile(
                key: const Key('syncJoin'),
                leading: const BLeadingIcon(Icons.login_rounded),
                title: const Text('Join existing vault'),
                enabled: !_busy,
                onTap: _join,
              ),
            ],
            if (configured) ...[
              if (s.needsPassphrase)
                ListTile(
                  key: const Key('syncRejoin'),
                  leading: const BLeadingIcon(Icons.login_rounded),
                  title: const Text('Enter new passphrase'),
                  enabled: !_busy,
                  onTap: _join,
                ),
              ListTile(
                key: const Key('syncChange'),
                leading: const BLeadingIcon(Icons.password_rounded),
                title: const Text('Change passphrase'),
                enabled: !_busy,
                onTap: _change,
              ),
              ListTile(
                key: const Key('syncForget'),
                leading: const BLeadingIcon(Icons.link_off_rounded),
                title: const Text("Forget this device's sync"),
                enabled: !_busy,
                onTap: _forget,
              ),
            ],
          ],
        ),
        if (s.heldDeletes > 0) ...[
          const SizedBox(height: 12),
          BPanel(
            key: const Key('massDeleteGuard'),
            tint: context.b.p.bad,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Device ${s.heldBy.map(shortDevice).join(', ')} deleted '
                    '${s.heldDeletes} items',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  const Text('Not applied yet.'),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        key: const Key('guardKeep'),
                        onPressed: _busy ? null : _keepMine,
                        child: const Text('Keep mine (restore them)'),
                      ),
                      FilledButton(
                        key: const Key('guardApply'),
                        onPressed: _busy ? null : _applyHeld,
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
