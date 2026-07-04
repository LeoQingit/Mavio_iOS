# Network Post-Agent Review Remediation Design

## Scope

Fix the actionable findings from the July 4 multi-agent network review while preserving the standing deferral for URL, host, path, and baseURL input-defense work.

## Goals

- Keep clean checkout behavior reproducible by ensuring newly required source, fixture, and CI support files are part of the submission boundary.
- Align Android proactive refresh failure notification with iOS for plain/custom auth sessions.
- Align iOS raw URLSession collection with the delegated collector backend-summary behavior.
- Reduce diagnostic leakage from response-controlled backend codes where the framework logs metadata.
- Make fixture metadata and remediation tracking reflect the code that now exists.

## Non-Goals

- Do not change URL, host, path, or baseURL validation behavior.
- Do not redesign public raw transport APIs in this pass.
- Do not change Android auth-session ownership/close policy in this pass.
- Do not convert Android custom decoder from suspend to sync in this pass.

## Design

### P0: Submission Boundary

The current working tree has new source, fixture, and Android CI support files that are required by modified code and tests. These files must be included in the eventual staged/committed change set. Verification will explicitly list them before completion.

### P1: Runtime Parity

Android `EndpointPipeline.refreshTokenBestEffortIfNeeded` will catch plain/custom `Exception` failures from `ReuseIfValid`, preserve cancellation, notify refresh failure when the existing policy says to notify, and rethrow the original error. It will not catch JVM fatal `Error`.

iOS raw `urlSession.bytes(for:)` response collection will use the same bounded backend summary scanner as the delegate collector for diagnostic-capped statuses. The collector should keep retained body memory bounded and stop at either summary completion or `NetworkError.maxBackendSummaryScanBytes`.

### P2: Diagnostics and Fixture Governance

Framework diagnostic summaries should not emit response-controlled backend code strings into logger-facing metadata. They should emit presence metadata while preserving typed `BackendError.code` on the error object.

Shared fixture metadata that is intended as contract must be asserted by both platforms or removed. The upload timeout `coverageNotes` fields will be asserted as present and non-empty.

Android bundled fixture mirror is a fallback, not a canonical parity gate. Documentation and CI validation should state that clearly unless a canonical external fixture checkout is enforced.

### P3: Backlog-Only API Decisions

Public raw iOS session APIs, Android auth ownership close semantics, Android public refresh internals, Android suspend custom decoder, and Android cache policy consumption remain decision issues. They are not safe to change blindly in a broad remediation batch.

## Verification

- iOS MavioNetwork package tests.
- Android `:mavio-network:check`.
- Smoke focused tests for backend tooling.
- CI configuration validator.
- Android fixture mirror validator.
- `git diff --check` across touched repos.
