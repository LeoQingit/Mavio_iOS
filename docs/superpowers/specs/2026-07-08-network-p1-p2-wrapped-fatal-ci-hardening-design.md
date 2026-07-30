# Network P1/P2 Wrapped Fatal And CI Hardening Design

## Scope

Fix the accepted P1/P2 findings from the latest multi-agent review.

In scope:
- Android runtime must recursively unwrap JVM fatal `Error` values from wrapped exceptions before converting failures to network/auth errors.
- Android refresh discard cleanup must not suppress or record wrapped fatal errors as recoverable drain failures.
- iOS network runners must verify the pinned Android Gradle wrapper immediately before invoking `./gradlew` inside runner scripts.
- iOS CI validator must reject runner logic that mutates Android Gradle wrapper, dependency verification metadata, or lockfiles before Gradle execution.

Out of scope:
- URL, host, path, or baseURL input defense changes.
- Gemini memory-backed upload hard caps.
- Android remote branch protection changes. Local required-context tracking may be updated, but remote GitHub configuration remains a human/ops action.
- P3 lifecycle/documentation cleanup unless touched directly by a P1/P2 fix.

## Design

Android runtime will use the existing `fatalErrorOrNull()` helper as the single fatal-detection primitive. Generic `catch (Exception)` paths in `EndpointPipeline` and manual `NetworkClient.refreshTokenIfNeeded()` will call it before cancellation handling, retry wrapping, refresh-failure notification, or terminal unauthorized fallback.

`TokenRefreshCoordinator` discard cleanup will check `discardError.fatalErrorOrNull()` before adding suppressed errors or recording drain failures. Recorded drain failures will also promote wrapped fatal errors when close/drain observes them later.

iOS runner hardening will add a small Android-wrapper verification helper and call it after `cd "$ANDROID_REPO"` and immediately before every Android `./gradlew` invocation controlled by iOS runner scripts. The Ruby CI validator will gain behavior probes that fail if runner scripts can write or replace `$ANDROID_REPO/gradlew`, wrapper files, dependency verification metadata, or lockfiles without detection.

## Testing

Use TDD:
- Add failing Android runtime tests for wrapped fatal in reactive 401, proactive auth, transport adapter, manual refresh, and discard cleanup paths.
- Add failing iOS validator probes for runner wrapper mutation and missing in-runner wrapper recheck.
- Implement minimal code to make targeted tests pass.
- Run broader Android network/app-networking tests, iOS package tests, validator tests, fixture mirror, and `git diff --check`.
