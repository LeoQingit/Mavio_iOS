# Network CI Supply Chain Hardening

Status: complete

## Parent

Review: 2026-06-28 Claude/Codex red-team network framework audit.

## What to build

Harden the network test and Android build supply chain so CI inputs are reproducible and less dependent on mutable upstream tags or distributions. The current workflows use floating action tags, Android Gradle wrappers do not pin distribution hashes, and Android dependencies are not locked.

## Acceptance criteria

- [x] Android Gradle wrappers include `distributionSha256Sum` for the configured distribution.
- [x] Android dependency locking or an equivalent reproducibility mechanism is enabled for the network-related Gradle projects.
- [x] Network GitHub Actions workflows use least-privilege `permissions`.
- [x] Critical third-party GitHub Actions are pinned to immutable SHAs or a documented approved policy explains any exceptions.
- [x] Verification proves wrapper and dependency changes do not alter network test behavior.

## Blocked by

- None - can start immediately

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew --version
./gradlew :mavio-network:test :mavio-app-networking:test
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby -e 'require "yaml"; Dir[".github/workflows/*.yml"].each { |f| YAML.load_file(f); puts f }'
```

## Completion notes

- Added Gradle 8.10.2 `distributionSha256Sum` to the Android root wrapper and the `mavio-network` wrapper.
- Enabled Gradle dependency locking for the Android root build and standalone `mavio-network` build.
- Generated lockfiles for the network-related Android projects: `mavio-network`, `mavio-app-networking`, `mavio-real-backend-test-support`, and `mavio-android-test-host`.
- Reverified on 2026-06-29 that the lockfiles are present in Git: the Android parent repository tracks `mavio-app-networking/gradle.lockfile`, `mavio-real-backend-test-support/gradle.lockfile`, and `mavio-android-test-host/gradle.lockfile`; `mavio-network/gradle.lockfile` is tracked by the `mavio-network` submodule, and the Android parent gitlink points at that submodule commit.
- Hardened network GitHub Actions workflows with `permissions: contents: read`, pinned `actions/checkout`, `actions/setup-java`, and `actions/upload-artifact` to full commit SHAs, and disabled checkout credential persistence.
- Reviews: Gradle and workflow subagent reviews identified the required hardening; final supply-chain review reported no blocking or non-blocking findings.
- Verified on 2026-06-28:
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --version`
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test`
  - `ruby -e 'require "yaml"; Dir[".github/workflows/*.yml"].each { |f| YAML.load_file(f); puts f }'`
  - `git diff --check` in iOS, Android root, and Android `mavio-network`
- Reverified on 2026-06-29:
  - `git cat-file -e HEAD:mavio-app-networking/gradle.lockfile`
  - `git cat-file -e HEAD:mavio-real-backend-test-support/gradle.lockfile`
  - `git cat-file -e HEAD:mavio-android-test-host/gradle.lockfile`
  - `git -C mavio-network cat-file -e HEAD:gradle.lockfile`
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon test`
