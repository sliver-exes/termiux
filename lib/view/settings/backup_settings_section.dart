import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/sync/backup_errors.dart';
import 'package:termiux/sync/backup_service.dart';
import 'package:termiux/sync/sync_file_picker.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/ui/b_theme_extensions.dart';
import 'package:termiux/ui/widgets/b_menu_row.dart';
import 'package:termiux/ui/widgets/b_section.dart';
import 'package:termiux/view/records/record_display.dart';
import 'package:termiux/view/settings/recently_deleted_screen.dart';
import 'package:termiux/view/settings/restore_backups_screen.dart';
import 'package:termiux/view/settings/restore_flow.dart';
import 'package:termiux/view/settings/settings_widgets.dart';
import 'package:termiux/view/settings/sync_dialogs.dart';

String scheduleLabel(BackupSchedule s) => switch (s) {
  BackupSchedule.off => 'Off',
  BackupSchedule.daily => 'Daily',
  BackupSchedule.weekly => 'Weekly',
};

/// "just now", "5 min ago", "3 h ago", "12 days ago" for a backup made at
/// [last].
String backupAgeLabel(DateTime last, DateTime now) {
  final d = now.difference(last);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
}

/// A backup older than a week is flagged amber.
bool backupIsStale(DateTime last, DateTime now) =>
    now.difference(last) > const Duration(days: 7);

/// Backups and Recently deleted. Backups are always encrypted; local-only
/// users (no sync vault) set a backup password here.
class BackupSettingsSection extends StatefulWidget {
  const BackupSettingsSection({super.key, this.service, this.picker});
  final BackupService? service;
  final SyncFilePicker? picker;

  @override
  State<BackupSettingsSection> createState() => _BackupSettingsSectionState();
}

class _BackupSettingsSectionState extends State<BackupSettingsSection> {
  late final BackupService? _svc = widget.service ?? Services.instance.backup;
  late final SyncFilePicker _picker =
      widget.picker ?? const DefaultSyncFilePicker();
  StreamSubscription<void>? _sub;
  String? _localPath;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _sub = _svc?.changes.listen((_) {
      _loadPath();
      if (mounted) setState(() {});
    });
    _loadPath();
  }

  Future<void> _loadPath() async {
    final path = await _svc?.localDirPath();
    if (mounted && path != _localPath) setState(() => _localPath = path);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _toast(String t, [BackupFix? fix]) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t),
          action: fix == null
              ? null
              : SnackBarAction(label: 'Fix', onPressed: () => _fix(fix)),
        ),
      );

  Future<void> _fix(BackupFix fix) async {
    final svc = _svc!;
    switch (fix) {
      case BackupFix.useDefaultFolder:
        await svc.useDefaultFolder();
        if (mounted) _toast('Backups now go to ${await svc.localDirPath()}.');
      case BackupFix.chooseFolder:
        await _chooseFolder();
      case BackupFix.setPassword:
        await _setPassword();
    }
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    try {
      final done = await action();
      if (done != null && mounted) _toast(done);
    } on SyncException catch (e) {
      final f = friendlyBackupError(e);
      if (mounted) _toast(f.message, f.fix);
    } on Object catch (e) {
      final f = friendlyBackupError(e, android: Platform.isAndroid);
      if (mounted) _toast(f.message, f.fix);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setPassword() async {
    final pass = await showNewPassphraseDialog(
      context,
      title: 'Backup password',
      confirmLabel: 'Set',
    );
    if (pass == null) return;
    await _run(() async {
      await _svc!.setBackupPassword(pass.next);
      return 'Backup password set. Keep it safe: backups cannot be opened without it.';
    });
  }

  Future<void> _backupNow() => _run(() async {
    final r = await _svc!.runNow(manual: true);
    return [
      if (r.localPath != null) 'Saved to the local folder',
      if (r.cloudPath != null) 'Saved to the cloud',
      ...r.errors,
    ].join('. ');
  });

  Future<void> _exportFile() => _run(() async {
    final bytes = await _svc!.build();
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final ok = await _picker.saveBackup('termiux-backup-$stamp.tvault', bytes);
    return ok ? 'Backup saved' : null;
  });

  // A backup is a few KB to a few MB; anything bigger is the wrong file.
  static const _maxImportBytes = 64 * 1024 * 1024;

  Future<void> _importFile() async {
    if (_busy) return;
    final path = await _picker.pickBackup();
    if (path == null || !mounted) return;
    final bytes = await _readImport(path);
    if (bytes == null || !mounted) return;
    await restoreFromBytes(context, _svc!, bytes);
  }

  /// Reads the picked file with the busy flag set; null (after a message)
  /// when it is too big or unreadable.
  Future<Uint8List?> _readImport(String path) async {
    setState(() => _busy = true);
    try {
      final file = File(path);
      if (await file.length() > _maxImportBytes) {
        if (mounted) _toast('Not a Termiux backup file');
        return null;
      }
      return await file.readAsBytes();
    } on Object catch (e) {
      final f = friendlyBackupError(e, android: Platform.isAndroid);
      if (mounted) _toast(f.message, f.fix);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseFolder() async {
    final svc = _svc!;
    if (Platform.isAndroid) {
      // Android only allows Downloads (MediaStore) or the app's own folder.
      final c = await showChoiceDialog(
        context,
        title: 'Backup folder',
        choices: const ['Downloads/Termiux/backups', 'App-private folder'],
      );
      if (c == null) return;
      if (c == 'App-private folder') {
        await svc.usePrivateFolder();
      } else {
        await svc.useDefaultFolder();
      }
      return;
    }
    final dir = await _picker.pickBackupFolder();
    if (dir != null) await svc.update((s) => s.localDir = dir);
  }

  Future<void> _pickSchedule() async {
    final svc = _svc!;
    final c = await showChoiceDialog(
      context,
      title: 'Automatic backups',
      choices: [for (final s in BackupSchedule.values) scheduleLabel(s)],
    );
    if (c == null) return;
    await svc.update(
      (s) => s.schedule = BackupSchedule.values.firstWhere(
        (e) => scheduleLabel(e) == c,
      ),
    );
  }

  Future<void> _pickKeep() async {
    final svc = _svc!;
    final c = await showChoiceDialog(
      context,
      title: 'Backups to keep',
      choices: const ['7', '14', '30', '60', '100'],
    );
    if (c != null) await svc.update((s) => s.keep = int.parse(c));
  }

  @override
  Widget build(BuildContext context) {
    final svc = _svc;
    if (svc == null) return const SizedBox.shrink();
    final s = svc.settings;
    final theme = Theme.of(context);
    final needsPassword = !svc.engine.isConfigured;
    final lastAt = s.lastBackupAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(s.lastBackupAt!);
    final now = DateTime.now();
    final stale = lastAt != null && backupIsStale(lastAt, now);
    final last = lastAt == null
        ? 'No backup yet'
        : 'Last backup ${backupAgeLabel(lastAt, now)}';
    return Column(
      key: const Key('backupSection'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('Backups', style: theme.textTheme.titleMedium),
        ),
        BPanel(
          tint: s.lastError != null ? context.b.p.bad : null,
          child: ListTile(
            key: const Key('backupStatus'),
            leading: BLeadingIcon(
              s.lastError != null
                  ? Icons.error_outline_rounded
                  : stale
                  ? Icons.warning_amber_rounded
                  : Icons.verified_rounded,
              key: stale ? const Key('backupStale') : null,
              color: stale && s.lastError == null ? context.b.p.warn : null,
            ),
            title: Text(last),
            subtitle: s.lastError != null
                ? Text(s.lastError!)
                : lastAt == null
                ? null
                : Text(formatDateTime(lastAt)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.lastFix != null)
                  TextButton(
                    key: const Key('backupFix'),
                    onPressed: _busy
                        ? null
                        : () => _fix(
                            BackupFix.values.firstWhere(
                              (f) => f.name == s.lastFix,
                              orElse: () => BackupFix.chooseFolder,
                            ),
                          ),
                    child: const Text('Fix'),
                  ),
                TextButton(
                  key: const Key('backupNow'),
                  onPressed: _busy ? null : _backupNow,
                  child: const Text('Back up now'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SettingsGroup(
          children: [
            ListTile(
              key: const Key('backupSchedule'),
              leading: const BLeadingIcon(Icons.schedule_rounded),
              title: const Text('Automatic backups'),
              subtitle: Text(
                '${scheduleLabel(s.schedule)}, checked at app start and resume',
              ),
              onTap: _pickSchedule,
            ),
            ListTile(
              key: const Key('backupKeep'),
              leading: const BLeadingIcon(Icons.history_rounded),
              title: const Text('Keep the last'),
              subtitle: Text('${s.keep} automatic backups per destination'),
              onTap: _pickKeep,
            ),
            SwitchListTile(
              key: const Key('backupLocal'),
              secondary: const BLeadingIcon(Icons.folder_rounded),
              title: const Text('Local folder'),
              subtitle: Text(_localPath ?? ''),
              value: s.localEnabled,
              onChanged: (v) => svc.update((x) => x.localEnabled = v),
            ),
            if (s.localEnabled)
              ListTile(
                key: const Key('backupFolder'),
                leading: const BLeadingIcon(Icons.folder_open_rounded),
                title: const Text('Choose folder'),
                onTap: _chooseFolder,
              ),
            SwitchListTile(
              key: const Key('backupCloud'),
              secondary: const BLeadingIcon(Icons.cloud_rounded),
              title: const Text('Cloud'),
              subtitle: Text(
                svc.cloudAvailable
                    ? 'In the sync folder under termiux/backups'
                    : 'Cloud sync off',
              ),
              value: s.cloudEnabled && svc.cloudAvailable,
              onChanged: svc.cloudAvailable
                  ? (v) => svc.update((x) => x.cloudEnabled = v)
                  : null,
            ),
            if (needsPassword)
              ListTile(
                key: const Key('backupPassword'),
                leading: const BLeadingIcon(Icons.password_rounded),
                title: Text(
                  svc.hasBackupPassword
                      ? 'Change backup password'
                      : 'Set backup password',
                ),
                subtitle: const Text(
                  'Backups are always encrypted; without a sync vault they '
                  'use this password.',
                ),
                onTap: _setPassword,
              ),
          ],
        ),
        SettingsGroup(
          children: [
            ListTile(
              key: const Key('backupRestore'),
              leading: const BLeadingIcon(
                Icons.settings_backup_restore_rounded,
              ),
              title: const Text('Restore from backup'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RestoreBackupsScreen(
                    service: svc,
                    backLabel: 'Backup & sync',
                  ),
                ),
              ),
            ),
            ListTile(
              key: const Key('backupExportFile'),
              leading: const BLeadingIcon(Icons.save_alt_rounded),
              title: const Text('Export now to a file'),
              enabled: !_busy,
              onTap: _exportFile,
            ),
            ListTile(
              key: const Key('backupImportFile'),
              leading: const BLeadingIcon(Icons.file_open_rounded),
              title: const Text('Import file'),
              enabled: !_busy,
              onTap: _importFile,
            ),
            ListTile(
              key: const Key('recentlyDeleted'),
              leading: const BLeadingIcon(Icons.delete_outline_rounded),
              title: const Text('Recently deleted'),
              subtitle: Text(
                '${svc.store.trash().length} item(s), kept '
                '${tombstoneRetention.inDays} days',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RecentlyDeletedScreen(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
