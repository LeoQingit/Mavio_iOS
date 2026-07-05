Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Close Medium runtime/security findings: caller-controlled iOS `NSError.domain` diagnostics, logging diagnostic schema drift where practical, and Android direct refresh cancellation after commit.

## Acceptance criteria

- [x] iOS diagnostic test proves unknown `NSError.domain` text is not logged verbatim.
- [x] Known system NSError domains still produce useful coarse diagnostics.
- [x] Android direct refresh callers observe cancellation rather than success when cancelled during or just after commit.
- [x] Focused SwiftPM and Android `TokenRefreshCoordinatorTest` tests pass.
- [x] Security/parity and code-quality reviewers approve.

## Completion notes

- iOS package commit `3912694` redacts non-system `NSError.domain` values to `custom` in `NetworkError.diagnosticSummary`.
- Android network commit `f9fb67d` re-checks caller cancellation after non-cancellable commit drain before returning a direct refresh result.
- TDD RED was observed for both new tests before implementation.
- Verified iOS with:
  `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/test(TransportFailureObservationRedactsCustomNSErrorDomain|TransportFailureObservationIncludesURLErrorAndNSErrorCodes|HTTPFailureLogIncludesSafeDiagnosticSummary)'`.
- Verified Android with:
  `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest' --rerun-tasks`.
- Security/logging and concurrency/cancellation reviewers reported no findings.

## Blocked by

- `2026-07-05-agent-review-phase-3-ios-terminal-401-reporting.md`
