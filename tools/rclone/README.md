# rclone for Android (librclone.so)

An arm64 Android build of [rclone](https://github.com/rclone/rclone), shipped as a
release asset and executed by the app from `nativeLibraryDir` as `librclone.so`.
Releases are tagged `rclone-<version>` (prerelease) and contain `librclone.so`,
`SHA256SUMS.txt` and `LICENSE-rclone.txt`.

## Rebuild

Run the `rclone-lib` workflow (Actions tab, or `gh workflow run rclone-lib.yml -f rclone_version=v1.76.0`).
It clones rclone at that tag, builds with the runner's Android NDK
(`GOOS=android GOARCH=arm64 CGO_ENABLED=1`, tags `android noselfupdate`) and publishes the release.
Re-running updates the existing release. Builds run only in CI.

## Credits

- rclone, by Nick Craig-Wood and the rclone contributors, MIT license:
  https://github.com/rclone/rclone (license copied as `LICENSE-rclone.txt`). We do not modify its source.
- The exec-from-`nativeLibraryDir` approach and build flags follow Round Sync:
  https://github.com/newhinton/Round-Sync (`rclone/build.gradle`).
