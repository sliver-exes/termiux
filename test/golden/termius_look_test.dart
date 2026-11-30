// Renders each main screen at the Termius baseline size (1080x2400 px at
// 420 dpi = 411.4 x 914.3 dp) and writes, per scene, a PNG plus a JSON dump of
// every text run and box (rect in dp, font size, colour, radius). The files
// land in $UI_DIFF_OUT (default build/ui_diff) and are compared with the
// Termius uiautomator dumps by tools/uidiff/diff.py.
//
// Run: flutter test test/golden/termius_look_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:termiux/app/services.dart';
import 'package:termiux/core/ui/termius_theme.dart';
import 'package:termiux/l10n/generated/app_localizations.dart';
import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/repositories/app_settings_repository.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/view/home/home_screen.dart';
import 'package:termiux/view/home/welcome_screen.dart';
import 'package:termiux/session/app_session.dart';
import 'package:termiux/session/session_manager.dart';
import 'package:termiux/sftp/sftp_client.dart';
import 'package:termiux/view/sftp/sftp_tabs_screen.dart';
import 'package:termiux/view/vault/host_editor.dart';

import '../support/ui2_support.dart' as s2;

const _dpr = 2.625;
const _rootKey = Key('uidiffRoot');
final _outDir = Platform.environment['UI_DIFF_OUT'] ?? 'build/ui_diff';

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xffffffff).toRadixString(16).padLeft(8, '0')}';

void _walk(RenderObject ro, List<Map<String, Object?>> out) {
  if (ro is RenderBox && ro.hasSize && ro.attached) {
    final r = ro.localToGlobal(Offset.zero) & ro.size;
    Map<String, Object?> rect() => {
      'l': r.left,
      't': r.top,
      'w': r.width,
      'h': r.height,
    };
    if (ro is RenderEditable) {
      final span = ro.text;
      final style = span?.style;
      out.add({
        'k': 'text',
        'text': span?.toPlainText(includePlaceholders: false).replaceAll('\n', ' ') ?? '',
        ...rect(),
        'size': style?.fontSize,
        'weight': style?.fontWeight?.value,
        'color': style?.color == null ? null : _hex(style!.color!),
        'family': style?.fontFamily,
        'height': style?.height,
      });
    } else if (ro is RenderParagraph) {
      final span = ro.text;
      final style = span.style;
      final plain = span.toPlainText(includePlaceholders: false);
      final icon =
          style?.fontFamily != null &&
          (style!.fontFamily!.contains('Icons') ||
              style.fontFamily!.contains('Symbols'));
      out.add({
        'k': icon ? 'icon' : 'text',
        'text': icon
            ? 'U+${plain.runes.first.toRadixString(16)}'
            : plain.replaceAll('\n', ' '),
        ...rect(),
        'size': style?.fontSize,
        'weight': style?.fontWeight?.value,
        'color': style?.color == null ? null : _hex(style!.color!),
        'family': style?.fontFamily,
        'height': style?.height,
      });
    } else if (ro is RenderDecoratedBox && ro.decoration is BoxDecoration) {
      final d = ro.decoration as BoxDecoration;
      if (d.color != null || d.border != null) {
        out.add({
          'k': 'box',
          ...rect(),
          'color': d.color == null ? null : _hex(d.color!),
          'radius': d.borderRadius?.resolve(TextDirection.ltr).topLeft.x,
          'border': d.border != null,
        });
      }
    } else if (ro is RenderPhysicalModel) {
      out.add({
        'k': 'box',
        ...rect(),
        'color': _hex(ro.color),
        'radius': ro.borderRadius?.topLeft.x,
        'mat': true,
      });
    } else if (ro is RenderPhysicalShape) {
      double? rad;
      final cl = ro.clipper;
      if (cl is ShapeBorderClipper) {
        final sh = cl.shape;
        if (sh is RoundedRectangleBorder) {
          rad = sh.borderRadius.resolve(TextDirection.ltr).topLeft.x;
        } else if (sh is StadiumBorder) {
          rad = r.height / 2;
        }
      }
      out.add({
        'k': 'box',
        ...rect(),
        'color': _hex(ro.color),
        'radius': rad,
        'mat': true,
      });
    }
  }
  if (ro is RenderOffstage && ro.offstage) {
    return;
  }
  if (ro is RenderIndexedStack) {
    var n = 0;
    ro.visitChildren((c) {
      if (n++ == ro.index) {
        _walk(c, out);
      }
    });
    return;
  }
  ro.visitChildren((c) => _walk(c, out));
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 600));
  Directory(_outDir).createSync(recursive: true);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_rootKey),
  );
  await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: _dpr);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$_outDir/$name.png').writeAsBytesSync(bd!.buffer.asUint8List());
  });
  final items = <Map<String, Object?>>[];
  _walk(tester.binding.renderViews.first, items);
  File('$_outDir/$name.json').writeAsStringSync(
    jsonEncode({
      'scene': name,
      'width': 1080 / _dpr,
      'height': 2400 / _dpr,
      'items': items,
    }),
  );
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
          theme: buildTermiusTheme(brightness: Brightness.light),
          home: home,
        ),
      ),
    ),
  );
  await s2.settle(tester, 3);
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await s2.settle(tester, 4);
}

/// flutter test only draws with the Ahem placeholder font, so load the real
/// ones: Inter from the app assets and the Material icon font from the SDK.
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
  Directory? dir = File(Platform.resolvedExecutable).parent;
  File? icons;
  while (dir != null && icons == null) {
    for (final rel in ['artifacts/material_fonts', 'material_fonts']) {
      final f = File('${dir.path}/$rel/MaterialIcons-Regular.otf');
      if (f.existsSync()) icons = f;
    }
    final parent = dir.parent;
    dir = parent.path == dir.path ? null : parent;
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  if (icons == null && root != null) {
    final f = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) icons = f;
  }
  if (icons != null) {
    final l = FontLoader('MaterialIcons')..addFont(bytes(icons.path));
    await l.load();
  } else {
    // ignore: avoid_print
    print('MaterialIcons font not found');
  }
}

Future<void> _try(String name, Future<void> Function() f) async {
  try {
    await f();
  } catch (e) {
    // ignore: avoid_print
    print('SCENE FAIL $name: $e');
  }
}

/// Listing with modes and dates, like the baseline server.
class _DatedSftp extends s2.ChmodSftp {
  _DatedSftp({super.files});

  @override
  Future<List<SftpEntry>> list(String path) async => [
    for (final e in await super.list(path))
      SftpEntry(
        name: e.name,
        isDirectory: e.isDirectory,
        size: e.size,
        modified: DateTime(2026, 11, 29, 10, 14),
        permissions: 0x1b4,
      ),
  ];
}

void main() {
  setUpAll(_loadFonts);
  testWidgets('termius look scenes', (tester) async {
    _surface(tester);

    await _try('welcome', () async {
      await _show(tester, WelcomeScreen(onDone: ({required bool openSync}) {}));
      await _shoot(tester, 'welcome');
    });

    // Data: one group with one host, like the baseline.
    final env = await s2.buildEnv(tester);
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
        ),
      );
      await env.services.hosts.save(
        const Host(label: 'demo-vm', address: '172.17.0.1', username: 'tester'),
      );
      await env.services.knownHosts.save(
        const KnownHost(
          hostPort: '172.17.0.1:22',
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:abc',
        ),
      );
      await env.services.keys.save(
        const SshKey(
          label: 'SSH Key',
          privateKeyPem: 'x',
          algorithm: 'ed25519',
        ),
      );
    });

    await _try('vaults', () async {
      await _show(tester, const HomeScreen());
      await _shoot(tester, 'vaults');
    });

    await _try('hosts', () async {
      await _tapKey(tester, 'vaultRow_hosts');
      await _shoot(tester, 'hosts');
    });

    await _try('dialog-add-menu', () async {
      await tester.tap(find.byType(FloatingActionButton).last);
      await s2.settle(tester, 4);
      await _shoot(tester, 'dialog-add-menu');
      await tester.tapAt(const Offset(10, 10));
      await s2.settle(tester, 4);
    });

    await _try('host-editor', () async {
      await _show(tester, const HomeScreen());
      final host = env.services.hosts.list().firstWhere(
        (h) => h.label == 'demo-vm',
      );
      unawaited(
        Navigator.of(tester.element(find.byType(HomeScreen))).push(
          MaterialPageRoute<void>(
            builder: (_) => HostEditor(host: host.copyWith(groupId: group.id)),
          ),
        ),
      );
      await s2.settle(tester, 4);
      await _shoot(tester, 'host-editor');
    });

    for (final (row, scene) in [
      ('keychain', 'keychain'),
      ('forwards', 'forwarding'),
      ('snippets', 'snippets'),
      ('knownhosts', 'known-hosts'),
    ]) {
      await _try(scene, () async {
        await _show(tester, const HomeScreen());
        await _tapKey(tester, 'vaultRow_$row');
        await _shoot(tester, scene);
      });
    }

    // The baseline device had the 1000 line back buffer.
    await tester.runAsync(
      () => AppSettingsRepository.instance.setTerminalScrollback(1000),
    );

    // Two open sessions, as on the baseline device: a terminal and SFTP.
    late AppSession termSession;
    late AppSession sftpSession;
    await tester.runAsync(() async {
      final conn = s2.Ui2Connection(s2.ChmodSftp());
      termSession = SessionManager.instance.create(
        const Host(
          id: 'term-host',
          label: 'tester@ip-172-31-26-211: ~',
          address: '172.17.0.1',
          username: 'tester',
          osId: 'ubuntu',
        ),
        SessionKind.terminal,
      )..attach(conn, shellSession: await conn.openShell());
      final sconn = s2.Ui2Connection(
        _DatedSftp(
          files: {
            '/home/tester/docs/readme.txt': [104, 105, 10, 104, 105, 10],
            '/home/tester/docs/blob.bin': List<int>.filled(3145728, 1),
          },
        ),
      );
      sftpSession = SessionManager.instance.create(
        const Host(
          id: 'sftp-host',
          label: 'demo-vm',
          address: '172.17.0.1',
          username: 'tester',
          osId: 'ubuntu',
        ),
        SessionKind.sftp,
      )..attach(sconn, sftpClient: await sconn.openSftp());
      sftpSession.sftpPath = '/home/tester/docs';
    });
    termSession.terminal.write(
      'individual files in /usr/share/doc/*/copyright.\r\n\r\n'
      'Ubuntu comes with ABSOLUTELY NO WARRANTY, to the extent permitted by\r\n'
      'applicable law.\r\n\r\n'
      'tester@ip-172-31-26-211:~\$ tester123',
    );

    await _try('connections', () async {
      await _show(tester, const HomeScreen());
      await tester.tap(find.text('Connections').last);
      await s2.settle(tester, 4);
      await _shoot(tester, 'connections');
    });
    await _try('settings', () async {
      await tester.tap(find.text('Settings').last);
      await s2.settle(tester, 4);
      await _shoot(tester, 'settings');
    });

    await _try('sftp', () async {
      SessionManager.instance.selectSftp(sftpSession);
      await _show(tester, const SftpTabsScreen());
      await _shoot(tester, 'sftp');
    });
    expect(Services.instance, isNotNull);
  });
}
