Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Harden Android close and auth lifecycle behavior without changing the accepted refresh commit drain semantics. `NetworkClient.close()` should attempt every owned close path even when one resource throws, app auth direct refresh calls should fail after close, and the production refresh client box should release its closed client reference.

## Acceptance criteria

- [x] `NetworkClient.close()` closes auth session even when owned transport close throws.
- [x] Multiple close failures preserve the primary failure and attach suppressed failures.
- [x] `AppAuthSessionCoordinator.loadRefreshedSession()` fails after close.
- [x] `AppAuthSessionCoordinator.commitRefreshedSession(...)` fails after close without updating `UserCore`.
- [x] `AppAuthSessionCoordinator` close/commit interleavings are covered by deterministic tests for drain-after-consume, close-before-commit, and reentrant close during commit.
- [x] `MavioAPIClient` clears the retained refresh client reference after closing it.
- [x] Focused `:mavio-network:test` and `:mavio-app-networking:test` lifecycle tests pass.

## Blocked by

None - can start immediately.

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android network submodule commit: `ef945f3`.
- Android root commit: `b04dbef`.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.network client close attempts auth session when owned transport close fails' --rerun-tasks`
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest --tests com.mavio.app.networking.MavioAPIClientTest --rerun-tasks`
- Spec review: PASS.
- Code quality review: no Critical or Important findings. Minor observations were non-blocking.
- Fourth-round test-hardening follow-up on 2026-06-29:
  - Added app-internal `UserSessionStore` seam so `AppAuthSessionCoordinator` close/commit ordering can be tested without broadening runtime behavior.
  - Added deterministic tests:
    - `commit that consumed token before close drains and updates user core`
    - `close winning the lock abandons a later commit`
    - `reentrant close from within commit does not deadlock app coordinator`
  - Verified:
    - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest'`
    - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-app-networking:test`
    - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon test`
