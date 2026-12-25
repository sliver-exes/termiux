# Termiux architecture (P0)

Targets: Android (primary) and Linux desktop. Flutter 3.44.0 / Dart ^3.11.5.
State management is the same as PVE Manager: plain `ChangeNotifier`
singletons for look/lock settings, `Stream`s from the record store for data,
`setState` in screens. No provider/riverpod/bloc. Do not add one.

## Layout

```
lib/
  main.dart                  Services.init() then runApp
  app/
    termiux_app.dart         MaterialApp: B theme, display scale, app lock gate
    services.dart            composition root: store, repositories, connectors
  core/                      copied from PVE Manager (MIT), see README credits
    ui/os_icons.dart         host OS icons
    settings/                AppPreferences, terminal font/size/zoom helpers
    security/                app lock (local_auth), FLAG_SECURE channel
    terminal/                terminal_keys.dart (sticky Ctrl/Alt, key sequences), pinch zoom
    theme/                   Material You colours (Android channel, null elsewhere)
  data/
    records/sync_record.dart SyncRecord + RecordType
    models/                  typed models: Host, HostGroup, Identity, SshKey, Snippet,
                             PortForward, KnownHost, AppSetting
    store/                   RecordStore (encrypted file), RecordRepository<T>, SecretStore
    repositories/            app_settings_repository.dart: SharedPreferences, device-local look settings
  crypto/                    VaultCrypto interface, RustVaultCrypto (default), DartVaultCrypto (test fake)
  ssh/                       SshConnector / SshConnection interfaces, RustSshConnector, SshRemoteOps,
                             key_tools, CredentialResolver, TOFU verifier
  sftp/                      SftpClient interface, RustSftpClient
  src/rust/                  generated flutter_rust_bridge bindings (committed)
  terminal/
    terminal_session.dart    TerminalSession interface
    rust_terminal_session.dart  TerminalSession over the Rust SSH shell
    extra_keys_bar.dart      THE two-row bar, byte-identical to PVE Manager (never edit)
    terminal_screen.dart     xterm view + bar over any TerminalSession
  rclone/rclone_runner.dart  RcloneRunner: exec rclone with --config
  sync/sync_engine.dart      SyncEngine interface only
  testing/fakes.dart         in-memory fakes (tests only)
  ui/                        design system "B" (bold minimal): tokens.dart, theme.dart
                             (buildBTheme/BThemeCache/buildAppTheme), b_theme_extensions.dart,
                             transitions.dart, accent_choice.dart, helpers.dart, widgets/b_*.dart
  view/                      shell UI: home (nav), hosts, settings, placeholders
packages/xterm/              vendored xterm.dart + boldAsBright patch
assets/fonts/                terminal fonts + FONTS.md
android/  linux/             platform runners
rust/  rust_builder/       Rust core and its cargokit build plugin
```

## Rust core (`rust/`, flutter_rust_bridge v2)

SSH, SFTP, key handling, OS detection, vault crypto and the server-to-server
transfer engine are Rust (crate `rust_lib_termiux`). Layout is the standard
`flutter_rust_bridge_codegen integrate` one:

```
rust/                    crate: src/api/*.rs (FRB input), tests/integration.rs, tests/docker/
rust_builder/            cargokit plugin: `flutter build apk|linux` compiles the crate
flutter_rust_bridge.yaml codegen config (rust_input crate::api -> lib/src/rust)
lib/src/rust/            GENERATED Dart bindings, committed (do not edit)
```

Regenerate after changing `rust/src/api/*.rs` (on a Linux box with Flutter and
Rust; never on the Mac): `flutter_rust_bridge_codegen generate`, then commit
`lib/src/rust/` and `rust/src/frb_generated.rs`.

Crates: `russh` 0.65 with the `ring` backend (no aws-lc-rs), `russh-sftp` 4,
`ssh-key` 0.7 (same version russh uses), `argon2`, `chacha20poly1305`.
Rust internals: `rust/src/api/` is one file per area (`ssh`, `sftp`, `keys`,
`vault`, `os_detect`, `transfer`, `common`, `error`). Each FRB-visible item has
a plain-closure twin marked `#[frb(ignore)]` (`open_shell_cb`, `read_cb`,
`transfer_core`, ...) that the integration tests call without Dart.

| Dart interface | Rust-backed class | Fake for tests |
|---|---|---|
| `SshConnector` / `SshConnection` | `lib/ssh/rust_ssh_connector.dart` (`RustSshConnector`, `RustSshConnection`) | `FakeSshConnector` |
| `SshRemoteOps` (exec, OS detect, forwards, server-to-server copy) | `RustSshConnection` (cast the connection) | none |
| `SftpClient` | `lib/sftp/rust_sftp_client.dart` (`RustSftpClient`, plus chmod, symlink, recursive delete, progress transfers) | `InMemorySftpClient` |
| `TerminalSession` | `lib/terminal/rust_terminal_session.dart` | `FakeTerminalSession` |
| `VaultCrypto` | `lib/crypto/rust_vault_crypto.dart` | `DartVaultCrypto` (test fake only) |
| key generate / import | `lib/ssh/key_tools.dart` (`KeyTools`) | none |

`Services.init()` calls `initRustCore()` (loads the library), then passes
`RustSshConnector` and one `RustVaultCrypto` to the store, the sync engine and
the backup service. `SshTarget.jumps` adds jump hosts (each hop is verified by
the same `verifyHostKey` callback). Rust errors arrive as `TxError` and are
mapped to `SshException` subclasses by `mapTxError`.

Host keys: the Rust side calls back into Dart for every hop with
`HostKeyInfo{host, port, keyType, fingerprint (SHA256:..)}`; `TofuHostKeyVerifier`
decides. `evaluate_known_host` (Rust) is the same Unknown / Match / Mismatch
table for UI code.

### Vault format v2 (`rust/src/api/vault.rs`)

* KDF: Argon2id v1.3, 32-byte output, stored parameters m (KiB), t, p and a
  random salt. Defaults m=65536 (64 MiB), t=3, p=1. `VaultCrypto.kdf` is
  `argon2id;m=65536;t=3;p=1` (every parameter; the sync engine compares it
  exactly).
* Seal: XChaCha20-Poly1305, fresh random 24-byte nonce per call.
  Bytes: `0x02 | nonce(24) | ciphertext | tag(16)`.
* AAD: caller bytes. The sync engine uses UTF-8 `"<record id>|<record type>"`
  (`vault_aad` builds it); a record opened under another id or type fails.
* Key check blob: `seal(key, "termiux-vault-check", aad="termiux-keycheck")`,
  stored in the header so a wrong passphrase is caught before any record.
* Header JSON (`vault_create` / `vault_unlock`):
  `{"v":2,"kdf":"argon2id","m":..,"t":..,"p":..,"salt":"<hex>","check":"<hex>"}`.
* `RustVaultCrypto.open` also reads the old v1 blobs (`nonce(12)|ct|tag`,
  AES-256-GCM) so existing store files stay readable; they are rewritten as v2
  on the next save. `DartVaultCrypto` (PBKDF2 + AES-GCM) stays a test fake.

### Server-to-server transfer (`rust/src/api/transfer.rs`)

The data never touches the phone. Over exec channels on the SOURCE host:

1. check `ssh` and `rsync` or `scp` (and `setsid`, `bash`, `timeout`);
2. reachability: `timeout 5 bash -c '</dev/tcp/H/P'`; failure is the typed
   `DestUnreachable` (the UI can offer a phone relay later);
3. `mktemp -d` (mode 700) as the work dir;
4. destination by key: generate an ephemeral ed25519 key in Rust, append
   `restrict <pub> termiux-temp-<uuid>` to the destination's authorized_keys
   (over the app's own connection to it), write the private key (600) and a
   known_hosts pinned to the destination host key we already trust into the
   work dir; destination by password only: an `SSH_ASKPASS` script reading a
   600 file, `SSH_ASKPASS_REQUIRE=force`, run under `setsid`;
5. run `rsync -a -s --info=progress2 -e "ssh -i KEY -o UserKnownHostsFile=TMP/kh
   -o StrictHostKeyChecking=yes -p PORT"` (or `scp -r`); `run.sh` has a `trap`
   that removes the work dir; progress lines are parsed into events;
6. cancel kills the process group on the source;
7. cleanup always runs, even after errors or cancel: the marker line is removed
   from the destination's authorized_keys and the work dir from the source;
   `TransferSummary.cleanup_ok` reports whether both are gone.

### Auto-reconnect (`lib/session/reconnect_*.dart`)

`AppSession` records how a connection ended (`DropInfo`): shell exit with a
status (`ShellHandle.exit_status`) is `remoteExit`, a stream end with the
connection still up after 2 s is `remoteEnded`, anything else is `transport`.
Only `transport` drops start `ReconnectController` (one per terminal session,
made by `SessionManager.reconnectFactory`): `BackoffPolicy` 1, 2, 4, 8, 16,
then 30 s (jitter +-20%, never above 30 s), max 10 attempts or 5 min. The tab
shows a small "Reconnecting... (attempt n)" banner; on success a new shell is
opened at the current terminal size, the xterm buffer is kept and a dim
`[reconnected]` line is written; after giving up the banner reads
"Disconnected - Tap to reconnect" (normal connect sheet). `ServicesReconnectConnector`
reuses stored credentials (plus a password typed at connect, memory only) and
`TofuHostKeyVerifier` with an ask callback that always answers false, so a
new or changed key is never trusted; auth failure, host key problems, passphrase
or keyboard-interactive prompts stop auto-reconnect and leave the normal
banner. Closing the tab disposes the controller (timer cancelled); app resume
retries at once (`SessionManager` lifecycle observer).
Gap: port forwards are not tied to sessions in the UI yet, so none are
re-established.

### Tests

* `cargo test --lib` in `rust/`: unit tests (vault, keys, OS probe fixtures,
  progress parsing).
* `rust/tests/docker/run.sh` (Linux with Docker): builds a Debian sshd image,
  starts two containers on one network and runs `tests/integration.rs`
  (password, key, encrypted key, TOFU and mismatch, PTY, SFTP, forwards, jump
  host, rsync and scp between the two containers in key and password mode,
  unreachable, cancel, cleanup checks). The tests skip when `TX_A_PORT` is
  unset. The image is our own (rsync, bash, util-linux), not
  `linuxserver/openssh-server`, because the source host needs those tools.
* Dart tests run without the native library; the Rust-backed classes are
  covered by the Rust integration tests.

## Data model and store

`SyncRecord { id (uuid v4), type, updatedAt (ms), deviceId, deleted, data }`.
Types: host, group, identity, sshkey, snippet, forward, knownhost, setting.
Typed models turn `data` into fields (`toData()` / `fromRecord`).

`RecordStore` (`lib/data/store/record_store.dart`):
- one file `termiux.store` in the app support dir: `"TMX1" | VaultCrypto.seal(...)`,
  JSON inside; whole set held in memory; written to `.tmp`, flushed, renamed;
- key: 32 random bytes in `SecretStore` (flutter_secure_storage), name
  `termiux.store_key`; `deviceId` (uuid) stored there too, so it is per install;
- `upsert`, `delete` (tombstone, data cleared), `query(type)`, `all()`,
  `get`, `changes({type})` stream, `merge(remote)` = last writer wins per
  record (`updatedAt`, tie: higher `deviceId`); `fromSync` marks merge events so
  a sync engine does not echo them;
- `updatedAt` is forced strictly increasing per record.
Use `RecordRepository<T>` (`Services.hosts` etc.) from UI code.

Device-local look settings (theme, accent, fonts, lock) stay in
SharedPreferences through `AppSettingsRepository`; they are not synced.
Secrets (passwords, private keys) live inside record data, so they are
encrypted at rest by the store; never log record data.

## Interfaces to complete in P1

- `SyncEngine` (`lib/sync/sync_engine.dart`): implemented by
  `VaultSyncEngine` (see Sync below).
- `RcloneRunner`: Android runs `<nativeLibraryDir>/librclone.so` (CI downloads
  it from release `rclone-v1.76.0` into `jniLibs/arm64-v8a`;
  `useLegacyPackaging = true` in `build.gradle.kts` extracts it; the Dart side
  gets the dir over channel `termiux/native`, Android only). Linux uses a
  bundled `rclone` next to the executable (`./`, `bin/`, `lib/`) or `rclone`
  from PATH. Config file: `<appSupport>/rclone.conf`, always `--config`.
- Linux caveats not yet handled: `local_auth` (app lock) and the Android-only
  channels have no Linux implementation (calls fail soft); flutter_secure_storage
  needs libsecret at build time. A Linux CI job comes later.

## Sync (`lib/sync/`)

`VaultSyncEngine` syncs the `RecordStore` through any rclone remote (crypt
remotes work as-is). Remote layout under `<remote>:<folder>/termiux/`:
`vault.json` (format, KDF name, salt, key-check blob, vaultId, recordsDir,
generation; no secrets), `records/<id>.bin` (one sealed record each, AAD
`"<id>|<type>"`), `backups/*.tvault`. The vault key is
`VaultCrypto.deriveKey(passphrase, salt)`, kept in `SecretStore`
(`termiux.sync_key`); local cursor/status in `sync_state.json`.

Sync = `lsjson` the records dir, one `copy --files-from` for new/changed
files (signature = modtime+size), open, `RecordStore.merge` (LWW, tombstone
wins an equal time, then higher deviceId), one `copy` for pending local
records (a record is pending when its stamp differs from what the remote is
known to hold). Idempotent and interrupt-safe: the cursor moves only after a
step succeeded. Tombstones older than 90 days are deleted remotely and
purged locally; nothing else is ever deleted, except the superseded
generation directory after a passphrase change. Passphrase change seals
everything into `records-g<n>/`, uploads it, writes `vault.json` last, then
removes the old directory; other devices see a changed salt and must join
again. Triggers (`SyncScheduler`): start, resume, 5 s after a local change;
the Settings "Sync now" does a full refetch. Backup `.tvault`: magic line,
JSON header (KDF data), base64 sealed JSON of all records.

Data safety (lib/sync):
- A delete keeps the record's data in its tombstone (Recently deleted:
  `RecordStore.trash/restore/purgeForever`) until GC at 90 days.
- Mass-delete guard: more than 5 incoming tombstones in one sync, or 3+ and
  more than 20% of live records, are held (`engine.held`) until
  `applyHeld()` or `keepMine()`; replace-imports use the same rule
  (`MassDeleteException`).
- `BackupService`: scheduled (off/daily/weekly, checked at start and resume)
  and manual `.tvault` backups to a local folder and/or `<remote>/termiux/
  backups/`; auto ones are `termiux-auto-<time>-<dev>.tvault` and rotated
  (keep N), manual ones never. Sealed with the vault key, or with a separate
  backup password when there is no vault; header (public) has counts, time,
  device. Restore = merge (default) or replace.
- A passphrase change runs a backup first and keeps the old `records-g<n>/`
  for 30 days (`retired` in `vault.json`).

`RcloneRunner` is faked by `lib/testing/fake_rclone.dart`; the integration
test (`test/rclone_sync_integration_test.dart`) needs a real `rclone` on PATH
(it skips otherwise).

## UI

Design direction B ("bold minimal dark"): flat near-black surfaces, hairline
dividers instead of cards, mono for anything technical, one accent used for
the active state. Everything lives in `lib/ui/`:

- `tokens.dart`: colours (`BPalette`), `AppSpace`, `AppRadius`, `AppSize`,
  `AppMotion`, `AppFont`, `AppAccent`. `const` only.
- `theme.dart`: `buildBTheme` (dark, and the light inverse), `BThemeCache`
  (one `ThemeData` per brightness and accent; never build a theme in `build`),
  `buildAppTheme` (app entry, Material You replaces only the accent).
- `b_theme_extensions.dart`: `BColors` (`context.b`), `StatusColors`, `ChartColors`.
- `widgets/`: `BRow`, `BSectionHeader`/`BPanel`, `BChip`, `BStatusDot`, `BButton`,
  `BTabBar`, `BNavBar`, `BSheet`/`showBSheet`, `BDialog`/`showBDialog`,
  `BProgress` (determinate, and `BProgress.indeterminate` for unknown totals:
  one shared animation), `BEmptyState`, `BInput`, `BIconTile`, `BMenuRow`,
  `BBackLabel`, `showBActionSheet`.
- Material 3 stays underneath (`NavigationBar`, `ListTile`, `Slider`, ...); B is
  applied through component themes. Light theme is kept (B inverse).

Perf rules (checked by `test/perf/perf_budget_test.dart`): no `BackdropFilter`,
no shadows, `const` subtrees, state scoped to the smallest listener, lazy lists,
`MediaQuery.sizeOf`/`textScalerOf` instead of `MediaQuery.of`. The extra-keys
bar (`lib/terminal/extra_keys_bar.dart`) is frozen. The old `Tx*`/`Glass*`
compatibility layer is gone; do not reintroduce it.

Native channels (Android `MainActivity.kt`): `termiux/privacy` (FLAG_SECURE),
`termiux/dynamic_color`, `termiux/native` (`nativeLibraryDir`),
`termiux/downloads` (`publish(path, name)`).

SFTP downloads (`lib/view/sftp/download_sink.dart`): the transfer writes to a
`DownloadTarget.localPath`, then `commit()` publishes it. Android
(`MediaStoreDownloadSink`) downloads into an app-private cache folder and
`DownloadsPublisher.kt` copies it on a background thread into
`Downloads/Termiux/` (MediaStore.Downloads with IS_PENDING on API 29+, no
permission; API 24-28 plain copy with `WRITE_EXTERNAL_STORAGE`,
`maxSdkVersion=28`), then the temp folder is deleted. Desktop
(`FolderDownloadSink`) asks for a folder and writes there directly.

## Conventions

- Imports: `package:termiux/...` only. No new state-management package.
- Do not edit `lib/terminal/extra_keys_bar.dart` (byte-identical copy of the
  bar class bodies; the user insists on this exact two-row bar).
- Keep platform-specific code behind small interfaces/locators.
- No code from AGPL projects (ServerBox) may be copied.
- Commit as `sliver-exes`, no AI attribution; never force-push.

## Run analyze and tests (Mac: Docker only, native arm64)

```sh
./.dockerrun.sh "flutter pub get && flutter analyze && flutter test"
```
(`.dockerrun.sh` runs `ghcr.io/cirruslabs/flutter:stable` with a `termiux_pub`
cache volume.) Never build APKs on the Mac; CI does it:
`.github/workflows/release.yml` (tag `v*` or manual run with `dry_run`; signed
with repo secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`). Release keystore:
`~/secrets/termiux-release.jks` (alias `termiux`), never committed.

## Keyboard-interactive auth

`ssh_connect` takes a Dart callback `(name, instructions, prompts{text, echo}) -> Option<Vec<String>>` next to the host-key verifier. After key and password auth fail, each `InfoRequest` round goes to the callback (`RustSshConnector` -> `keyboardInteractive` -> `ConnectController.askKeyboardInteractive`, or a dialog in the legacy `open_host_terminal.dart`); `None` cancels auth. Zero-prompt rounds get an empty reply; a single non-echo prompt matching /password/i is answered once with the stored password (`plan_kbd_round`, unit tested); a repeat means a wrong password (`AuthFailed`). The stored password is never sent to other prompts. Jump hosts use the same callback. Responses are never logged.
