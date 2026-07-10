# Network Auth and CI Hardening Design

## Scope

This batch closes the remaining high-priority auth lifecycle, parity, and CI trust gaps from the July 7 review cycle. URL, host, path, and baseURL input-defense issues remain out of scope.

## Design

1. iOS auth invalidation must no longer end at an empty UI hook. `UserCore.setLoginVC()` becomes a real app signal on the main actor, and `ContentView` observes it to present the current SwiftUI login-required state. The app currently has no dedicated login module, so the behavior is intentionally minimal and testable.
2. Android proactive refresh commit failures use the same notification predicate as iOS: commit-stage `Unauthorized` reports refresh failure before throwing, while stale/local commit failures do not notify.
3. Android reentrant close/drain waits for the skipped in-flight refresh it actually skipped, rather than treating global `inFlights.isEmpty()` as proof that the reentrant flight finished.
4. Android Gradle dependency-verification validator rejects any executable line containing a `gradlew` invocation that is not the single approved direct command shape.
5. The shared auth-401 replay fixture gains a proactive refresh failure case so both platforms lock the same terminal unauthorized/reporting behavior.

## Testing

Each slice is test-first:

- iOS XCTest verifies `UserCore.setLoginVC()` posts the login-required signal.
- Android pipeline tests verify proactive commit unauthorized reports once.
- Android coordinator tests verify reentrant close waits for the specific skipped flight.
- Android validator tests verify wrapped `bash -c './gradlew ...'` is rejected.
- Shared fixture tests fail first on the new `proactiveRefreshFailure` field, then pass on both platforms.

## Non-Goals

- No new public network API.
- No broad UI/navigation framework.
- No Android GitHub branch protection changes in code.
- No URL, host, path, or baseURL input-defense changes.
