# Worker handoff (final, 2026-11-29)

## Releases
| Tag | Commit | Release run | Assets |
|---|---|---|---|
| v0.1.0 | e8be0b5 (tag obj 8c1ba3f) | 46266912886 | termiux-v0.1.0-android-armv8.apk, termiux-v0.1.0-linux-x64.tar.gz, SHA256SUMS.txt, SHA256SUMS-linux.txt |
| v0.1.1 | 8a9d79a (tag obj 9167547) | 46269456829 | termiux-v0.1.1-android-armv8.apk, termiux-v0.1.1-linux-x64.tar.gz, SHA256SUMS.txt, SHA256SUMS-linux.txt |

- Checksums verified with `sha256sum -c` for both releases.
- APK signer cert SHA-256 (v2 block, same for both):
  `A7:F5:28:0D:8F:0E:19:16:08:AE:3C:0A:A0:08:5C:D0:17:69:17:CF:59:E1:50:2A:24:4F:DF:B4:C4:C3:0A:53`

## What works (tested: flutter analyze clean, flutter test 198 pass / 6 skipped, cargo test --lib 24 pass; CI test.yml + release dry run green)
- Termius-style shell: theme (Inter, Simple Icons), nav shell, vault pages, host editor, welcome; UI-2 entry points (startConnect, ConnectionsTab, openSftp, openServerToServerTransfer) wired in.
- Host keys: TOFU with first-use prompt; any mismatch (incl. different key type for a known host) is blocked by default and replacing needs double confirmation; null verifier rejects.
- Licences: README credits, FONTS.md, LICENSE-rclone.txt, THIRD_PARTY_RUST.txt, in-app Settings > About & licences.
- v0.1.1:
  - Keyboard-interactive auth: Rust callback -> ConnectController.askKeyboardInteractive (FRB 2.13.0 codegen). Stored password only auto-answers a single non-echo /password/ prompt; everything else (e.g. OTP) asks the user.
  - Android SFTP downloads published to Downloads/Termiux via MediaStore (API 29+, IS_PENDING); API 24-28 fallback with WRITE_EXTERNAL_STORAGE maxSdkVersion=28.
  - Silent auto-reconnect for transport drops: backoff 1,2,4,8,16,30s (+-20% jitter, cap 30s, 10 attempts / 5 min), inline banner, "[reconnected]" marker, scrollback kept; never auto-trusts host keys, stops on any needed interaction; tap-to-reconnect after giving up; retry on app resume.

## Known gaps
- Not run on a real phone yet (adb not reachable from this VM). MediaStore Kotlin is CI-compiled only.
- No sshd integration test for keyboard-interactive or shell exit_status (Docker sshd harness lacks kbd-int).
- Auto-reconnect does not re-establish port forwards (forwards aren't tied to sessions); no Android network-change callback (resume only); reconnect banners lack widget tests.
- THIRD_PARTY_RUST.txt: 55 Android/Windows/wasm-only crates listed without licence field (offline metadata).
- LICENSE-rclone.txt is the standard MIT text with rclone's copyright line, not copied from rclone's COPYING; compare when online.
- PVE Manager fork commit SHA not recorded in README.
- `~/termiux-ux/UX-SPEC.md` and screenshots were never on this VM; UI not checked against them.
- Remote branch `wip/ui1-shell` is the stale pre-rebase copy (no force-push); the merged history is `wip/ui1-shell-rebased`. Feature branches feat/kbd-interactive, feat/mediastore-downloads are merged and can be deleted.
- Some UI tests rely on real-time waits (drainWrites/settle); may flake on slow CI.

## Next steps
1. Install v0.1.1 APK on the phone (download from the GitHub release, check SHA256SUMS and the cert above), and smoke-test: connect, host-key prompt/mismatch, kbd-int/OTP host, SFTP download lands in Downloads/Termiux, airplane-mode toggle -> auto-reconnect.
2. Compare the UI with UX-SPEC.md screenshots.
3. Add a kbd-int sshd to the integration harness; widget tests for reconnect banners.
4. Fill the missing crate licences and replace LICENSE-rclone.txt with rclone's actual COPYING.

## Problems
- None blocking.
