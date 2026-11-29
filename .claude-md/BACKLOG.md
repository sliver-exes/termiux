> RESUME HERE
> Task: Rust core (russh via flutter_rust_bridge v2) DONE and wired into Services.init(); CI has Rust + build-linux.
> Last: pushed; dry_run CI checked (see git log / release workflow runs).
> Next: UI for SFTP browser, keychain (KeyTools), jump host picker, server-to-server transfer screen (SshRemoteOps.transferTo);
> phone relay fallback when TransferDestUnreachable; use detectOs for host icons.
> Open: Android OS detect (needs uname -o), Windows hosts untested, scp mode has no progress, Dart tests cannot load the native lib.
> Rust: change rust/src/api/*.rs, then `flutter_rust_bridge_codegen generate` on a Linux box, commit lib/src/rust + frb_generated.rs.
> Tests: rust/tests/docker/run.sh on a Linux box with Docker (integration), cargo test --lib (unit).

- Keychain/Snippets/SFTP screens are placeholders.
- Jump hosts: Rust supports them (SshTarget.jumps); host editor UI does not set them yet.
