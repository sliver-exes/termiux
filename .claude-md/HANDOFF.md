# Worker handoff

## Done
- Added `.github/workflows/test.yml` (workflow_dispatch only, SHA-pinned): flutter analyze + test (3.44.0), cargo test --lib.

## Next
- Rebase/fix/merge `wip/ui1-shell`; release dry run; self-review; tag v0.1.0; v0.1.1 features.

## Problems
- `~/termiux-ux/UX-SPEC.md` (and screenshots) is not on this VM; working from code + ARCHITECTURE.md.

- [Opus, 12:06 UTC] UX spec NOW AVAILABLE at ~/termiux-ux/UX-SPEC.md (+ android/ linux/ screenshots, UX-SPEC.html). Use it for the Termius-style screens before tagging v0.1.0.

## UI-1 shell green (latest)
- Done: wip/ui1-shell rebased on main; analyze clean, flutter test 147 pass (6 skipped), cargo test --lib 21 pass. Merged to main.
- Test fixes: ui_harness themed() now has l10n delegates; new drainWrites() helper; shell/recently-deleted tests no longer await store.flush() in tearDown (hung on fake-async continuations).
- Next: UI-2 polish / further UI work. Problems: none.

## Pre-release audit fixes (latest)
- Done: TOFU verifier treats any key mismatch (incl. different key type) as mismatch; null verifier rejects; legacy host-key dialog blocked by default + double confirm; evaluate_known_host documented as unused (FRB API); licence files, in-app About & licences page, THIRD_PARTY_RUST.txt, README credits refreshed; de-flaked two UI test waits.
- Next: release dry run; tag v0.1.0. Problems: PVE Manager fork SHA not recorded anywhere; Android-only crates' licences not resolvable offline (listed by name in THIRD_PARTY_RUST.txt).

## feat/kbd-interactive (v0.1.1)
- Done: real keyboard-interactive auth (Rust callback loop + pure plan_kbd_round, FRB 2.13.0 regenerated, Dart connector/controller/legacy dialog wired, fakes + tests). Branch pushed, not merged.
- Next: review and merge. No sshd kbd-int integration case (docker harness has no kbd-int setup). Problems: none.
