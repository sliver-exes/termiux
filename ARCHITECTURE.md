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
    termiux_app.dart         MaterialApp: glass theme, display scale, app lock gate
    services.dart            composition root: store, repositories, connectors
  core/                      copied from PVE Manager (MIT), see README credits
    ui/                      glass design system (GlassCard, GlassAppBar, tokens, accent)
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
  crypto/vault_crypto.dart   VaultCrypto interface + DartVaultCrypto default
  ssh/                       SshConnector / SshConnection interfaces, CredentialResolver, TOFU verifier
  sftp/sftp_client.dart      SftpClient interface
  terminal/
    terminal_session.dart    TerminalSession interface
    extra_keys_bar.dart      THE two-row bar, byte-identical to PVE Manager (never edit)
    terminal_screen.dart     xterm view + bar over any TerminalSession
  rclone/rclone_runner.dart  RcloneRunner: exec rclone with --config
  sync/sync_engine.dart      SyncEngine interface only
  testing/fakes.dart         in-memory fakes (tests only)
  view/                      shell UI: home (nav), hosts, settings, placeholders
packages/xterm/              vendored xterm.dart + boldAsBright patch
assets/fonts/                terminal fonts + FONTS.md
android/  linux/             platform runners
```

## Rust core boundary (decided after P0 started)

SSH, SFTP and vault crypto are NOT implemented in Dart. A Rust core
(russh via flutter_rust_bridge, to live under `rust/`) will implement:

| Dart interface | File | Fake for tests |
|---|---|---|
| `SshConnector` / `SshConnection` | `lib/ssh/ssh_connector.dart` | `FakeSshConnector` |
| `SftpClient` | `lib/sftp/sftp_client.dart` | `InMemorySftpClient` |
| `TerminalSession` | `lib/terminal/terminal_session.dart` | `FakeTerminalSession` |
| `VaultCrypto` | `lib/crypto/vault_crypto.dart` | (use `DartVaultCrypto` with few PBKDF2 iterations) |

Rules for the Rust agent: implement the interface, then pass the instance to
`Services(ssh: ...)` in `Services.init()` (currently `UnavailableSshConnector`,
so connecting shows "The SSH core is not part of this build yet"). Keep the
Dart interfaces stable; extend by adding methods with defaults only if needed.
`DartVaultCrypto` is the reference for the sealed format
(`nonce(12) | ciphertext | tag(16)`, AES-256-GCM); a Rust `VaultCrypto` must
read and write the same bytes, because existing store files stay readable.
`deriveKey` differs (PBKDF2 in Dart, Argon2id planned in Rust): store
`VaultCrypto.kdf` next to the salt.

The terminal screen takes a `TerminalSessionOpener` (`(cols, rows) =>
Future<TerminalSession>`), not an SSH type. `view/hosts/open_host_terminal.dart`
builds the opener for a host: credentials, password prompt, TOFU host-key
dialogs, connect, `openShell`.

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

Minimal shell, not polished: bottom navigation (Hosts, SFTP, Keychain,
Snippets, Settings), host list with groups and search, host editor, terminal.
SFTP, Keychain and Snippets are `ComingSoonScreen`. A UI spec (Termius UX) is
being captured; restyle against it later. New screens use English literals;
only the copied settings/lock screens use `lib/l10n/app_en.arb`.

Native channels (Android `MainActivity.kt`): `termiux/privacy` (FLAG_SECURE),
`termiux/dynamic_color`, `termiux/native` (`nativeLibraryDir`).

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
