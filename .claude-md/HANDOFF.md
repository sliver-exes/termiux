# Worker handoff

## Done
- test.yml (workflow_dispatch only, SHA-pinned): flutter analyze/test (3.44.0), cargo test --lib.
- UI-1 Termius-style shell rebased, tests fixed, merged to main (7942132). Rebased branch kept as `wip/ui1-shell-rebased` (old remote `wip/ui1-shell` left untouched, no force-push).
- Release dry run green (SessionService.kt compiled first time, no fix needed).
- Self-review: extra_keys_bar.dart identical to aadfe84; only SSH + rclone network destinations; host-key mismatch blocked by default (fixed key-type downgrade gap, null verifier now rejects, legacy dialog needs double confirmation); no secrets logged; licences added (LICENSE-rclone.txt, THIRD_PARTY_RUST.txt, in-app About & licences page, README refresh).
- **v0.1.0 released**: tag 8c1ba3f -> e8be0b5. Assets: APK (armv8), linux-x64 tarball, SHA256SUMS*.txt (verified OK). APK signer cert SHA-256 A7:F5:28:0D:8F:0E:19:16:08:AE:3C:0A:A0:08:5C:D0:17:69:17:CF:59:E1:50:2A:24:4F:DF:B4:C4:C3:0A:53.

## v0.1.1 (in progress, no tag yet)
- Done: merged feat/kbd-interactive and feat/mediastore-downloads into main (clean except HANDOFF.md); CI test + release dry run green on the merge (Kotlin DownloadsPublisher compiled).
- Done: silent auto-reconnect (BackoffPolicy 1,2,4,8,16,30s +-20%, max 10 attempts / 5 min; only transport drops; host-key, auth, passphrase, kbd-int and exit-status never retried; same strict TOFU verifier answering false; marker `[reconnected]`; Rust `ShellHandle.exit_status` added, FRB regenerated). Version 0.1.1+2.
- Next: tag v0.1.1 (not done by this worker run), verify release assets.

## Problems
- Auto-reconnect gaps: port forwards are not tied to sessions in the UI so none are re-established; no Android network-callback hook (retry happens on app resume only); no sshd integration test for exit_status.
- `~/termiux-ux/UX-SPEC.md` (and screenshots) not on this VM; worked from code + ARCHITECTURE.md.
- THIRD_PARTY_RUST.txt: 55 Android/Windows/wasm-only crates listed without licence (offline cargo metadata only resolved x86_64 Linux).
- Rust v0.1.0 kbd-int answered every prompt with the stored password (fixed in v0.1.1).

## feat/kbd-interactive (v0.1.1)
- Done: real keyboard-interactive auth (Rust callback loop + pure plan_kbd_round, FRB 2.13.0 regenerated, Dart connector/controller/legacy dialog wired, fakes + tests). Branch pushed, not merged.
- Next: review and merge. No sshd kbd-int integration case (docker harness has no kbd-int setup). Problems: none.
