import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// App name and version shown on the licence page. Keep in sync with
/// `version:` in pubspec.yaml (a test checks it).
const String kAppName = 'Termiux';
const String kAppVersion = '0.3.1';

/// Bundled third-party licence texts: (package label, asset path).
const List<(String, String)> kBundledLicenses = [
  ('Inter', 'assets/licenses/Inter-LICENSE.txt'),
  ('JetBrains Mono', 'assets/licenses/LICENSE-JetBrainsMono-OFL.txt'),
  ('Fira Code', 'assets/licenses/LICENSE-FiraCode-OFL.txt'),
  ('Source Code Pro', 'assets/licenses/LICENSE-SourceCodePro-OFL.txt'),
  ('Ubuntu Mono', 'assets/licenses/LICENSE-UbuntuMono-UFL.txt'),
  ('Simple Icons', 'assets/licenses/LICENSE-simple-icons.txt'),
  ('rclone', 'assets/licenses/LICENSE-rclone.txt'),
  ('PVE Manager', 'assets/licenses/LICENSE-PVE-Manager.txt'),
  (
    'Termux terminal-emulator and terminal-view',
    'assets/licenses/LICENSE-Termux-Apache-2.0.txt',
  ),
  ('Rust crates (russh, tokio, ...)', 'assets/licenses/THIRD_PARTY_RUST.txt'),
];

bool _registered = false;

/// Registers [kBundledLicenses] with Flutter's [LicenseRegistry] so they show
/// up on the page opened by `showLicensePage`. Idempotent.
void registerBundledLicenses([Future<String> Function(String path)? load]) {
  if (_registered && load == null) return;
  _registered = true;
  final loader = load ?? rootBundle.loadString;
  for (final (name, path) in kBundledLicenses) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([name], await loader(path));
    });
  }
}
