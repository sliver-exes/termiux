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
| [PVE Manager](https://github.com/Canary233/PVE_Manager) | Canary233 | MIT (`LICENSE-PVE-Manager`) | git HEAD at fork time (2026-11) | Copied: glass design system (`lib/core/ui`), accent picker and Reduce transparency, app lock (`lib/core/security`, `lib/view/lock`), terminal themes (black default, Tango), font/size/pinch-zoom/display-size settings, key helpers (`lib/core/terminal/terminal_keys.dart`), the two-row `TerminalExtraKeysBar` (byte-identical), settings repository (trimmed). Changed: package name, privacy/dynamic-colour channel names, removed Proxmox and alert parts, trimmed l10n to the used strings. |
| [xterm.dart](https://github.com/leynier/xterm.dart) (fork of TerminalStudio/xterm.dart by xuty) | xuty, leynier | MIT (`packages/xterm/LICENSE`) | 4.0.0 @ 9bfa02d | Vendored in `packages/xterm`. Patch carried over from PVE Manager: opt-in `boldAsBright` (`NOTICE.md` lists the files). Example app removed. |
| [russh](https://github.com/Eugeny/russh) | Eugeny and contributors | Apache-2.0 | to be pinned in `rust/` | Planned SSH/SFTP engine (via flutter_rust_bridge, Rust core, not in P0). |
| [rclone](https://github.com/rclone/rclone) | Nick Craig-Wood and contributors | MIT | v1.76.0 (`rclone-v1.76.0` release asset `librclone.so`) | Run as an external binary for sync; unmodified. |
| [Simple Icons](https://simpleicons.org) | Simple Icons contributors | CC0-1.0 (`assets/os/LICENSE-simple-icons.txt`) | simple_icons 16.23.0 font | OS logos for host tiles: 24 glyph outlines (ubuntu, debian, fedora, archlinux, ...) converted unchanged to SVG in `assets/os/`, drawn with flutter_svg. |
| [dartssh2](https://github.com/TerminalStudio/dartssh2) | TerminalStudio | MIT | not used | Considered and dropped when SSH moved to the Rust core; credited because the xterm.dart terminal widget comes from the same project family. |
| Ubuntu Mono | Canonical / Dalton Maag | Ubuntu Font Licence 1.0 | google/fonts `main` | Bundled, unmodified (`assets/fonts/LICENSE-UbuntuMono-UFL.txt`). |
| Inter | Rasmus Andersson | SIL OFL 1.1 (`assets/fonts/Inter-LICENSE.txt`) | 4.1 | Bundled, unmodified: app UI font. |
| JetBrains Mono | JetBrains | SIL OFL 1.1 | 2.304 | Bundled, unmodified. |
| Fira Code | Nikita Prokopov (tonsky), Mozilla | SIL OFL 1.1 | 6.2 | Bundled, unmodified. |
| Source Code Pro | Adobe | SIL OFL 1.1 | 2.042R-u | Bundled, unmodified. |

Font sources and checksums: `assets/fonts/FONTS.md`. Dart/Flutter packages
(cryptography, uuid, path_provider, shared_preferences, flutter_secure_storage,
local_auth, intl, ...) are used unmodified under their pub.dev licences.

## Licence

MIT, see `LICENSE`. Copyright (c) 2026 sliver-exes; portions copyright (c)
Canary233 (PVE Manager, MIT).
