// Polish audit: renders every screen at 1.0x and 1.3x text scale into
// $UI_DIFF_OUT/audit/<scale>/<scene>.png and prints a line for every layout
// overflow (the yellow/black stripe error). Not a pass/fail golden: a person
// looks at the PNGs. Opt-in (about 90 s):
//   UI_AUDIT=1 flutter test test/golden/polish_audit_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:termiux/app/services.dart';
import 'package:termiux/core/security/app_lock_controller.dart';
import 'package:termiux/core/settings/app_preferences.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/sync/sync_file_picker.dart';
import 'package:termiux/sync/sync_models.dart';
import 'package:termiux/testing/fake_rclone.dart';
import 'package:termiux/ui/theme.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/lock/app_lock_gate.dart';
import 'package:termiux/view/settings/appearance_settings_section.dart';
import 'package:termiux/view/settings/backup_settings_section.dart';
import 'package:termiux/view/settings/recently_deleted_screen.dart';
import 'package:termiux/view/settings/restore_backups_screen.dart';
import 'package:termiux/view/settings/security_settings_section.dart';
import 'package:termiux/view/settings/settings_widgets.dart';
import 'package:termiux/view/settings/sync_settings_section.dart';
import 'package:termiux/view/settings/terminal_settings_section.dart';
import 'package:termiux/view/sftp/dual_sftp_screen.dart';
import 'package:termiux/view/sftp/sftp_tabs_screen.dart';
import 'package:termiux/view/transfer/transfers_screen.dart';
import 'package:termiux/view/vault/forward_pages.dart';
import 'package:termiux/view/vault/group_editor.dart';
import 'package:termiux/view/vault/host_editor.dart';
import 'package:termiux/view/vault/identity_editor.dart';
import 'package:termiux/view/vault/key_pages.dart';
import 'package:termiux/view/vault/logs_page.dart';
import 'package:termiux/view/vault/snippet_pages.dart';

import '../support/sync_device.dart';
import '../support/ui2_support.dart' as s2;

class _NoPicker implements SyncFilePicker {
  @override
  Future<String?> pickBackup() async => null;
  @override
  Future<String?> pickRcloneConf() async => null;
  @override
  Future<String?> pickBackupFolder() async => null;
  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async => false;
}

final _enabled = (Platform.environment['UI_AUDIT'] ?? '').isNotEmpty;
const _dpr = 2.625;
const _rootKey = Key('auditRoot');
final _out = Platform.environment['UI_DIFF_OUT'] ?? 'build/ui_diff';

class _Lock extends AppLockController {
  _Lock() {
    enabled = true;
  }
  @override
  Future<void> load() async {
    loaded = true;
    notifyListeners();
  }

  @override
  Future<bool> isAuthAvailable() async => true;

  @override
  Future<bool> authenticate(String reason) async => false;
}

late double _scale;
late Brightness _brightness;
final _log = <String>[];
final _errs = <FlutterErrorDetails>[];

Future<void> _loadFonts() async {
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(bytes('assets/fonts/Inter-$w.ttf'));
  }
  await inter.load();
  final mono = FontLoader('UbuntuMono')
    ..addFont(bytes('assets/fonts/UbuntuMono-Regular.ttf'))
    ..addFont(bytes('assets/fonts/UbuntuMono-Bold.ttf'));
  await mono.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  final f = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (f.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(bytes(f.path));
    await l.load();
  }
}

void _surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = _dpr;
  const pad = FakeViewPadding(top: 32.4 * _dpr, bottom: 48 * _dpr);
  tester.view.padding = pad;
  tester.view.viewPadding = pad;
  addTearDown(tester.view.reset);
}

Future<void> _show(WidgetTester tester, Widget home) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: _rootKey,
      child: KeyedSubtree(
        key: UniqueKey(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: buildAppTheme(brightness: _brightness),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(_scale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    ),
  );
  await s2.settle(tester, 3);
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 600));
  final dir = Directory(
    '$_out/audit/${_brightness.name}-${_scale.toStringAsFixed(1)}',
  )..createSync(recursive: true);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_rootKey),
  );
  await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: _dpr);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    File('${dir.path}/$name.png').writeAsBytesSync(bd!.buffer.asUint8List());
  });
  final seen = <String>{};
  for (final d in _errs) {
    final msg = d.exceptionAsString().split('\n').first;
    final text = d.toString();
    final m = RegExp(r'error-causing widget was:\s*\n\s*(.*)').firstMatch(text);
    final key = '$msg @ ${m?.group(1)?.trim()}';
    if (seen.add(key)) {
      _log.add('ERR ${_brightness.name}-${_scale.toStringAsFixed(1)}/$name: $key');
    }
  }
  _errs.clear();
}

Future<void> _scene(
  WidgetTester tester,
  String name,
  Future<void> Function() body,
) async {
  try {
    await body();
    await _shoot(tester, name);
  } catch (e) {
    _log.add('SCENE FAIL $name: ${e.toString().split('\n').first}');
  }
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await s2.settle(tester, 4);
}

Future<void> _empties(WidgetTester tester) async {
  await _scene(tester, 'welcome-none', () async {
    await _show(tester, const HomeScreen());
  });
  for (final (row, scene) in [
    ('hosts', 'e-hosts'),
    ('keychain', 'e-keychain'),
    ('forwards', 'e-forwarding'),
    ('snippets', 'e-snippets'),
    ('knownhosts', 'e-known-hosts'),
  ]) {
    await _scene(tester, scene, () async {
      await _show(tester, const HomeScreen());
      await _tapKey(tester, 'vaultRow_$row');
    });
  }
  await _scene(tester, 'e-connections', () async {
    await _show(tester, const HomeScreen());
    await tester.tap(find.text('Connections').last);
    await s2.settle(tester, 4);
  });
  await _scene(tester, 'e-logs', () async => _show(tester, const LogsPage()));
  await _scene(
    tester,
    'e-transfers',
    () async => _show(tester, const TransfersScreen()),
  );
  await _scene(
    tester,
    'e-trash',
    () async => _show(tester, const RecentlyDeletedScreen()),
  );
  await _scene(
    tester,
    'lock',
    () async => _show(
      tester,
      AppLockGate(
        controller: _Lock(),
        child: const Scaffold(body: Text('secret')),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);
  for (final (b, sc) in [
    (Brightness.dark, 1.0),
    (Brightness.dark, 2.0),
    (Brightness.light, 1.0),
    (Brightness.light, 2.0),
  ]) {
    testWidgets('audit ${b.name} $sc', skip: !_enabled, (tester) async {
      _brightness = b;
      _scale = sc;
      _log.clear();
      FlutterError.onError = _errs.add;
      _surface(tester);
      final env = await s2.buildEnv(tester);
      await _empties(tester);

      late HostGroup group;
      await tester.runAsync(() async {
        group = await env.services.groups.save(
          const HostGroup(name: 'Production'),
        );
        await env.services.hosts.save(
          Host(
            label: 'prod-1',
            address: '10.0.0.6',
            username: 'tester',
            groupId: group.id,
            tags: const ['web', 'eu'],
          ),
        );
        await env.services.hosts.save(
          const Host(
            label: 'a-very-long-host-label-for-overflow-testing',
            address: 'very-long-host-name.example.internal',
            username: 'administrator',
          ),
        );
        await env.services.knownHosts.save(
          const KnownHost(
            hostPort: '172.17.0.1:22',
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:abcdefghijklmnopqrstuvwxyz0123456789',
          ),
        );
        await env.services.keys.save(
          const SshKey(
            label: 'SSH Key',
            privateKeyPem: 'x',
            algorithm: 'ed25519',
          ),
        );
        await env.services.snippets.save(
          const Snippet(label: 'update', command: 'sudo apt update && upgrade'),
        );
      });

      for (final (row, scene) in [
        ('hosts', 'hosts'),
        ('keychain', 'keychain'),
        ('forwards', 'forwarding'),
        ('snippets', 'snippets'),
        ('knownhosts', 'known-hosts'),
      ]) {
        await _scene(tester, scene, () async {
          await _show(tester, const HomeScreen());
          await _tapKey(tester, 'vaultRow_$row');
        });
      }
      await _scene(tester, 'vaults', () async {
        await _show(tester, const HomeScreen());
      });
      await _scene(tester, 'hosts-add-menu', () async {
        await _show(tester, const HomeScreen());
        await _tapKey(tester, 'vaultRow_hosts');
        await tester.tap(find.byType(FloatingActionButton).last);
        await s2.settle(tester, 4);
      });
      await _scene(tester, 'host-editor', () async {
        await _show(tester, HostEditor(host: env.services.hosts.list().first));
      });
      await _scene(tester, 'host-editor-new', () async {
        await _show(tester, const HostEditor());
      });
      await _scene(tester, 'group-editor', () async {
        await _show(tester, const GroupEditor());
      });
      await _scene(tester, 'snippet-editor', () async {
        await _show(tester, const SnippetEditor());
      });
      await _scene(tester, 'forward-editor', () async {
        await _show(tester, const ForwardEditor());
      });
      await _scene(tester, 'key-generate', () async {
        await _show(tester, const KeyGenerateEditor());
      });
      await _scene(tester, 'key-import', () async {
        await _show(tester, const KeyImportEditor());
      });
      await _scene(tester, 'identity-editor', () async {
        await _show(tester, const IdentityEditor());
      });
      await _scene(tester, 'settings', () async {
        await _show(tester, const HomeScreen());
        await tester.tap(find.text('Settings').last);
        await s2.settle(tester, 4);
      });
      late SyncDevice dev;
      await tester.runAsync(() async {
        final tmp = Directory.systemTemp.createTempSync('termiux_audit_');
        addTearDown(() => tmp.deleteSync(recursive: true));
        final rclone = FakeRclone(Directory(p.join(tmp.path, 'remote'))..createSync());
        dev = await SyncDevice.create(
          'a',
          rclone,
          tmp,
          clock: () => DateTime.now().millisecondsSinceEpoch,
          config: const SyncConfig(remote: 'fake', folder: 'sync'),
        );
      });
      await _scene(tester, 'settings-backup', () async {
        await _show(
          tester,
          Scaffold(
            appBar: AppBar(title: const Text('Backup & sync')),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                SyncSettingsSection(engine: dev.engine, picker: _NoPicker()),
                BackupSettingsSection(service: dev.backup),
              ],
            ),
          ),
        );
      });
      await _scene(tester, 'restore-backups', () async {
        await _show(tester, RestoreBackupsScreen(service: dev.backup));
      });
      await _scene(tester, 'settings-appearance', () async {
        await _show(
          tester,
          const SettingsSubPage(
            title: 'Appearance',
            child: AppearanceSettingsSection(),
          ),
        );
      });
      await _scene(tester, 'settings-security', () async {
        await _show(
          tester,
          SettingsSubPage(
            title: 'Security',
            child: SecuritySettingsSection(controller: _Lock()),
          ),
        );
      });
      await _scene(tester, 'settings-font', () async {
        await _show(
          tester,
          const SettingsSubPage(
            title: 'Font & colours',
            child: FontColoursSection(),
          ),
        );
      });

      await tester.runAsync(() async {
        final conn = s2.Ui2Connection(s2.ChmodSftp(files: {
          '/home/tester/docs/readme.txt': [104, 105, 10],
          '/home/tester/docs/a-very-long-file-name-that-needs-ellipsis-to-fit.tar.gz':
              List<int>.filled(3145728, 1),
        }));
        final sess = SessionManager.instance.create(
          const Host(
            id: 'sftp-host',
            label: 'demo-vm',
            address: '172.17.0.1',
            username: 'tester',
            osId: 'ubuntu',
          ),
          SessionKind.sftp,
        )..attach(conn, sftpClient: await conn.openSftp());
        sess.sftpPath = '/home/tester/docs';
        SessionManager.instance.selectSftp(sess);
      });
      await _scene(tester, 'sftp', () async {
        await _show(tester, const SftpTabsScreen());
      });
      await _scene(tester, 'dual-sftp', () async {
        await _show(tester, const DualSftpScreen());
      });
      await _scene(tester, 'connections', () async {
        await _show(tester, const HomeScreen());
        await tester.tap(find.text('Connections').last);
        await s2.settle(tester, 4);
      });

      // ignore: avoid_print
      print('AUDIT ${b.name} $sc\n${_log.join('\n')}');
      expect(AppPreferences.instance, isNotNull);
      expect(Services.instance, isNotNull);
    });
  }
}
