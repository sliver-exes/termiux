# Termiux performance pass (branch perf/opt, from feat/tx-v032 8dc0878)

## How it was measured
`test/perf/perf_bench_test.dart`: timed `tester.pump` calls (build + layout + paint, no GPU raster) and
`debugOnRebuildDirtyWidget` rebuild counters. Debug JIT on a Linux container, so absolute times are not phone
times: read them as before/after ratios. Rebuild counts are exact. Results go to `build/perf/*.json`.
Before = the same test file run on 8dc0878; after = this branch.

| Scenario | Before | After |
|---|---|---|
| Connections: 6 live terminal cards, output at 20 Hz, 100 frames | 1778 rebuilds, 36 card rebuilds, 140 ms total pump time | 70 rebuilds, 0 card rebuilds (only the preview text rebuilds, 28x), 25 ms |
| Terminal keyboard-inset animation, 84 frames | 4384 rebuilds, TerminalView rebuilt 80x, 233 ms | 2628 rebuilds, TerminalView rebuilt 0x, 174 ms |
| Host list scroll, 400 hosts, 60 frames | median 4.5 ms, 286 ms total | median 4.6 ms, 288 ms (no change) |
| Host list sort menu x10 | 42 ms | 39 ms (within noise) |
| SFTP 2000 entries: scroll 40 frames | median 2.2 ms | 2.3 ms (no change) |
| SFTP 2000 entries: search keystroke frame | median 11.7 ms | 13.2 ms (same work per keystroke; see below) |
| Tab switch x12 (4 terminals) | 168 ms total | 161 ms (no change) |
| Glass sheet open x5 | 73 ms | 75 ms (no change in the headless harness) |

Honest reading: the headless harness shows the wins that are CPU/rebuild work (Connections cards, terminal during
keyboard animation). It cannot see GPU cost, so the blur removal (below) is not in the table; it removes a
saveLayer plus a 24-sigma blur per frame from every glass sheet and was invisible anyway (opaque fill). Host list,
SFTP scroll, tab switch and sheet open were already cheap per frame in this harness; no gain claimed.
Not measured on the phone (no taps allowed; install + launch + crash log only).

## Changes
- `core/ui/glass_chrome.dart`: GlassSurface no longer wraps an opaque fill in BackdropFilter/ClipRRect (the tint
  is opaque, so the blur showed nothing). Dialog barrier blur kept (modal).
- `view/connections/connections_tab.dart`: the 4 Hz terminal preview text lives in a ValueNotifier; only a
  RepaintBoundary + Text rebuilds, not the card.
- `view/terminal/terminal_pane.dart`: terminal view subtree built once per session change and reused by every
  keyboard-inset frame, inside a RepaintBoundary.
- `view/sftp/sftp_screen.dart`, `view/vault/entry_list_page.dart`: sorted/filtered rows cached per
  (listing, sort, hidden, query); lower-cased keys computed once per listing (no toLowerCase in the comparator).
- `core/offload.dart`: JSON encode/decode of the vault file and of backups runs on a background isolate above
  32 KB (small vaults stay inline). Used in RecordStore and BackupCodec.
- `app/services.dart`: Rust init and app-dir lookup in parallel, sync/backup init in parallel, and the start-up
  sync waits for the first frame.
- Release: `--split-debug-info=build/symbols` added to the APK build (smaller AOT snapshot).

## Not done, with the reason
- PlatformView mode (TLHC instead of Hybrid Composition for the Termux view): input and selection cannot be
  verified without taps on the phone, so `initExpensiveAndroidView` stays. packages/termux_terminal_view untouched.
- Moving Dart work into Rust: vault seal/open are already Rust (`frb(sync)`, microseconds per record); no Dart hot
  spot showed up in the numbers to justify a new frb function. Making them async would need codegen.yml.
- Tab switch: each tab is a new route + a new TerminalPane by design; unchanged to keep the look.

## Cleanup (dead code, structure)
Dart (excluding generated code): 23981 -> 23420 lines in lib/ (-561), plus 3 files removed:
- `lib/terminal/terminal_screen.dart` (464 lines, only reachable from the dead `openHostTerminal`) and
  `test/terminal_screen_test.dart`; `GlassAppBar` with it.
- `lib/view/common/host_os_avatar.dart` (42, unreferenced).
- `open_host_terminal.dart` renamed `host_dialogs.dart`; `openHostTerminal` and `_askPassword` deleted.
- Unreferenced members: SyncRecordListener, terminalScreenBackgroundColor, terminalBackgroundCssColor, _toCssColor,
  AppSession.markDropped/markConnecting, ReconnectController.timerPending, BackupService.usesDefaultFolder,
  TransferQueue.hasActive, Tx.darkGrey4/chipLightPressed, GlassTokens.bgBottom/cardFill/cardHighlight.
- 17 unused l10n keys (PVE leftovers) removed from app_en.arb; generated files regenerated.
- All pubspec and Cargo dependencies checked: every one is used.
Split (no behaviour change): tx_widgets.dart 979 -> 388 + tx_forms + tx_surfaces; sftp_screen.dart 1212 -> 950
(+ breadcrumb, queue panel, text editor); terminal_tabs_screen.dart 614 -> 329 (+ session_top_bar, host_picker_sheet);
terminal_pane.dart (+ keyboard_up); key_pages.dart (+ key_detail, identity_editor). SftpScreen state (~800
lines) is one State class and was not split.
analysis_options.yaml: strict-casts, strict-raw-types, directives_ordering, prefer_final_locals, prefer_const_*,
unawaited_futures, avoid_dynamic_calls, cancel_subscriptions, close_sinks and more; all findings fixed
(`dart fix --apply` for 40, hand fixes for the rest).
Rust (8667 -> see git): `Cargo.toml [lints.clippy] unwrap_used/expect_used = deny` (tests exempt), poisoned-mutex
`lock()` helper replaces 7 `.lock().unwrap()`, `.expect("checked")` in transfer.rs became a TxError, rustfmt.toml
(max_width 120, Max heuristics) and `cargo fmt` applied (generated file skipped), doc comments on ~55 public
items, crate docs. New CI job `rust-lint` in test.yml (fmt --check, clippy --lib -D warnings, pedantic
informational). thiserror error type and tokio timeouts/cancellation already existed. frb API unchanged (doc
comments only change the generated Dart docs; regenerate with codegen.yml when convenient).
`lib/terminal/extra_keys_bar.dart` is byte-identical (sha256 e72ff329...).

## Startup memory (vc 2041, S23 Ultra, monkey launch, no taps)
Before (dumpsys meminfo, KB): 25 s after launch TOTAL 143948 (Native 17538, Dalvik 2221+1294, .so mmap 16729, EGL mtrack 69552, GL mtrack 13556, Unknown 9985).
About 60 s after launch it peaked at 315-325 MB (EGL mtrack 209-219 MB, GL 32 MB, Native 27 MB) and settled to ~188 MB (EGL ~80 MB) within 2 min.
Findings: the 314 MB is a transient GPU-buffer peak (EGL/GL mtrack = Graphics, 80% of PSS), not Dart, Rust or Go. No librclone is loaded (rclone is a process started on demand); only libapp, libflutter, libdartjni and librust_lib_termiux are mapped (Rust is needed for vault crypto at start). Services.init does small file reads only. The Termux PlatformView exists only inside TerminalPane. Bundled fonts/images are not decoded at start (only app-icon picker uses Image.asset).
Change: image cache capped at 100 images / 24 MiB (default 1000 / 100 MiB).
After (vc 2042): the phone's foreground was another app, so Termiux had no GPU surface: TOTAL 80-86 MB (Native 25.5, Dalvik 1.5, .so mmap 19.4, Graphics 9.8). Foreground EGL numbers could not be re-measured without bringing the app to the front (no taps allowed); the peak is GPU buffers, which the image-cache cap does not touch.
