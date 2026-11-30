# Termiux

Private SSH, SFTP and sync app for Android (and Linux desktop), modelled on
Termius. Flutter 3.44, state in plain `ChangeNotifier`s and streams, no
state-management package. Status: P0 scaffold (data store, interfaces, shell
UI, terminal with the two-row key bar, CI). SSH/SFTP/crypto arrive as a Rust
core; see [ARCHITECTURE.md](ARCHITECTURE.md).

APKs are built only by GitHub Actions (tag `v*`, or run "Release" with
`dry_run`). Local checks:

```sh
./.dockerrun.sh "flutter analyze && flutter test"
```

## Credits and licences

Everything below is used under its own licence. Licence texts ship in the
repo next to the code, as noted.

| Project | Author | Licence | Version | What we use / changed |
|---|---|---|---|---|
| Launcher icons | Termiux project | Project licence | 2026-11 | The two selectable app icons (`assets/app_icons`, `android/app/src/main/res`, `linux/icons`) are original artwork made for this project, not taken from another work. |
| [PVE Manager](https://github.com/Canary233/PVE_Manager) | Canary233 | MIT (`LICENSE-PVE-Manager`) | git HEAD at fork time (2026-11) | Copied: glass design system (`lib/core/ui`), accent picker and Reduce transparency, app lock (`lib/core/security`, `lib/view/lock`), terminal themes (black default, Tango), font/size/pinch-zoom/display-size settings, key helpers (`lib/core/terminal/terminal_keys.dart`), the two-row `TerminalExtraKeysBar` (byte-identical), settings repository (trimmed). Changed: package name, privacy/dynamic-colour channel names, removed Proxmox and alert parts, trimmed l10n to the used strings. |
| [Termux](https://github.com/termux/termux-app) (`terminal-emulator` and `terminal-view` modules; built on jackpal's Terminal Emulator for Android) | Termux developers, jackpal, The Android Open Source Project | Apache-2.0 for these two modules (the rest of termux-app is GPLv3 and is not used; `assets/licenses/LICENSE-Termux-Apache-2.0.txt`) | v0.118.3, commit 5b657c6adf4304e5198951ce815fe0205dcac29c | Vendored Java sources in `packages/termux_terminal_view`, used as the Android terminal view. Changed: `TerminalSession` no longer final (so `RemoteTerminalSession` can extend it: remote byte stream, no pty), optional bold-as-bright in `TerminalRenderer`, `R` import path in the selection classes, JNI library not built. Full list in `packages/termux_terminal_view/NOTICE`. |
| [xterm.dart](https://github.com/leynier/xterm.dart) (fork of TerminalStudio/xterm.dart by xuty) | xuty, leynier | MIT (`packages/xterm/LICENSE`) | 4.0.0 @ 9bfa02d | Vendored in `packages/xterm`. Patch carried over from PVE Manager: opt-in `boldAsBright` (`NOTICE.md` lists the files). Example app removed. |
| [russh](https://github.com/warp-tech/russh) | Eugeny, warp-tech and contributors | Apache-2.0 | 0.65.4 (`rust/Cargo.lock`) | SSH engine of the Rust core, used via flutter_rust_bridge. |
| [russh-sftp](https://github.com/AspectUnk/russh-sftp) | AspectUnk | Apache-2.0 | 4.0.0 | SFTP client over russh. |
| [ssh-key](https://github.com/RustCrypto/SSH) | RustCrypto developers | Apache-2.0 OR MIT | 0.7.0-rc.12 | Private key parsing, generation and fingerprints. |
| [tokio](https://github.com/tokio-rs/tokio) | Tokio contributors | MIT | 1.54.1 | Async runtime of the Rust core. |
| [argon2](https://github.com/RustCrypto/password-hashes) | RustCrypto developers | MIT OR Apache-2.0 | 0.6.0 | Key derivation for the vault and backups. |
| [chacha20poly1305](https://github.com/RustCrypto/AEADs) | RustCrypto developers | Apache-2.0 OR MIT | 0.11.0 | Authenticated encryption of the vault and backups. |
| [flutter_rust_bridge](https://github.com/fzyzcjy/flutter_rust_bridge) | fzyzcjy | MIT | 2.13.0 | Dart to Rust bindings (generated code in `lib/src/rust`). |
| [rclone](https://github.com/rclone/rclone) | Nick Craig-Wood and contributors | MIT (`LICENSE-rclone.txt`) | v1.76.0 (`rclone-v1.76.0` release asset `librclone.so`) | Run as an external binary for sync; unmodified. |
| [Simple Icons](https://simpleicons.org) | Simple Icons contributors | CC0-1.0 (`assets/os/LICENSE-simple-icons.txt`) | simple_icons 16.23.0 font | OS logos for host tiles: 24 glyph outlines (ubuntu, debian, fedora, archlinux, ...) converted unchanged to SVG in `assets/os/`, drawn with flutter_svg. |
| [dartssh2](https://github.com/TerminalStudio/dartssh2) | TerminalStudio | MIT | not used | Considered and dropped when SSH moved to the Rust core; credited because the xterm.dart terminal widget comes from the same project family. |
| Ubuntu Mono | Canonical / Dalton Maag | Ubuntu Font Licence 1.0 | google/fonts `main` | Bundled, unmodified (`assets/fonts/LICENSE-UbuntuMono-UFL.txt`). |
| Inter | Rasmus Andersson | SIL OFL 1.1 (`assets/fonts/Inter-LICENSE.txt`) | 4.1 | Bundled, unmodified: app UI font. |
| JetBrains Mono | JetBrains | SIL OFL 1.1 | 2.304 | Bundled, unmodified. |
| Fira Code | Nikita Prokopov (tonsky), Mozilla | SIL OFL 1.1 | 6.2 | Bundled, unmodified. |
| Source Code Pro | Adobe | SIL OFL 1.1 | 2.042R-u | Bundled, unmodified. |

Every Rust crate in the build, with its licence, is listed in
`THIRD_PARTY_RUST.txt`. All bundled licence texts (fonts, Simple Icons,
rclone, PVE Manager, Rust crates) are copied to `assets/licenses/` and shown
in the app under Settings > About & licences, together with the Flutter
package licences.

Font sources and checksums: `assets/fonts/FONTS.md`. Dart/Flutter packages
(cryptography, uuid, path_provider, shared_preferences, flutter_secure_storage,
local_auth, intl, ...) are used unmodified under their pub.dev licences.

## Licence

MIT, see `LICENSE`. Copyright (c) 2026 sliver-exes; portions copyright (c)
Canary233 (PVE Manager, MIT).
