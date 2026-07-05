# Network Rereview Remediation Design

## Scope

This remediation addresses the 2026-07-05 multi-agent rereview findings for the dual iOS/Android network framework. It focuses on runtime lifecycle correctness, real-backend cleanup safety, contract fixture coverage, CI gate semantics, and public API/documentation drift.

URL, host, path, and baseURL input-defense changes remain explicitly deferred. Findings in that family may be documented as intentional backlog, but this remediation will not change runtime URL/baseURL validation behavior.

## Goals

- Preserve iOS `finishTasksAndInvalidate()` semantics after owner release.
- Ensure real-backend timeout/KILL paths clean test secrets and disposable accounts as far as safely possible.
- Remove release-gate paths where device phases can be skipped yet reported as a successful release gate.
- Tighten dual-platform fixture coverage for known redirect/progress drift points.
- Clarify public API surfaces that were intentionally kept public.
- Reconcile issue/docs drift that can mislead later agents.

## Non-Goals

- No new host allowlist, path traversal, URL, baseURL, or SSRF runtime enforcement.
- No unapproved iOS auth close/drain behavior change.
- No Gradle signature-verification rollout before build-governance approval.
- No attempt to run real-backend tests without required secrets/devices.

## Decisions

1. `ManagedURLSession.finishTasksAndInvalidate()` means finish, not cancel. Once a managed session enters `.finishing`, `deinit` must not upgrade it to `invalidateAndCancel()`.
2. Real-backend release workflow must not allow `run_device_tests=false` to produce a release-gate green result. The selected policy is to remove or fail that skip path.
3. Parent runners must own cleanup knowledge for child-created secrets when parent timeouts can kill child traps.
4. iOS disposable-account cleanup may use a cleanup token after registration, but deletion must remain constrained to generated disposable account identifiers and safe diagnostics.
5. Android auth refresh public types remain supported advanced integration API. The fix is documentation/source-audit coverage, not narrowing the already-approved public surface.
6. Android upload-file replay safety must not silently replay mutable file content. The minimal acceptable contract is deterministic rejection or documented/tested stable-file precondition before automatic replay.
7. Fixture additions should describe observable contract points, not encode implementation-only details.

## Remediation Slices

### Slice 1: iOS Managed URLSession Finish Lifecycle

Change `ManagedURLSession` so `.finishing` remains a terminal non-cancel invalidation state. Update the existing regression that currently expects deinit to cancel after finish.

Verification: focused SwiftPM test for `ManagedURLSession` lifecycle, then full package tests.

### Slice 2: Real-Backend Cleanup And Release-Gate Semantics

Add parent-level cleanup registration for:

- iOS simulator verification-code file paths and launchctl env keys used by app-hosted XCTest.
- Android instrumentation app-private verification-code file.

Update release workflow validation so skipped device phases cannot count as the release gate. Update iOS CLI/XCTest disposable-account cleanup to attempt deletion after registration even if profile verification fails, while retaining generated-account safety checks.

Verification: shell validator probes for cleanup commands and skip failure semantics; unit tests for cleanup-after-registration failure where practical.

### Slice 3: Android Runtime Replay/Close Semantics

For upload-file replay, add tests proving mutable files are not silently replayed with changed content. Implement the narrowest stable-file guard or explicit rejection for replay-unsafe file mutations.

For `closeAndDrain()`, either add transport quiescence if current abstractions can support it safely, or document and source-test that drain is scoped to auth session while transport close is cancellation-only. Prefer implementation only if it can be proven deterministic without broad OkHttp rewiring.

Verification: Android focused unit tests and strict Gradle test run.

### Slice 4: Contract Fixture Coverage Gaps

Add shared fixture coverage for:

- Redirect multi-hop behavior and documented platform difference around Android's 5-hop cap.
- Upload progress inputs containing `1.0` before decode success, ensuring both platforms do not emit terminal success progress early.

Verification: iOS and Android fixture tests with external fixtures.

### Slice 5: CI And Coverage Signal Hardening

Add or wire coverage thresholding for Android `mavio-app-networking`, and make `network-unit` jobs depend on the config gate or expose a clear aggregate check.

Keep real-backend automatic PR/push gating as a governance decision because it requires secrets/devices. The release workflow itself must still fail closed for skipped device phases.

Verification: Android/iOS CI validators and local Gradle coverage checks.

### Slice 6: API And Documentation Reconciliation

Update Android docs/source audits for:

- `AuthSessionRefreshLoading` and `CoordinatedAuthSession` refresh-loading methods as supported advanced integration API.
- `makeTestingClient(...)` as supported test/debug API or narrow it if existing callers allow.
- `TransientTransportException` as supported integration/test hook or narrow it if tests do not need public access.

Update docs/issues for:

- Stale SHAs and obsolete repo-variable pin instructions.
- Complete issues that still carry `ready-for-agent`.
- Android issue files missing `Status:`.
- Deferred URL/baseURL parity wording, without runtime validation changes.

Verification: source audit tests where API surface is intentionally public, plus docs grep checks for stale SHA/status patterns.

## Implementation Approach

Use TDD for every runtime behavior change. Each failing test must be observed before production code changes. CI/script changes should be guarded by local validators or shell probe tests. Work should be split into phases so independent iOS runtime, script cleanup, Android runtime, fixture, CI, and documentation tasks can be assigned to subagents without overlapping write scopes.

## Review Strategy

After implementation, run:

- Focused tests per slice.
- Full SwiftPM package tests for `MavioNetwork`.
- Android strict Gradle tests for `mavio-network` and `mavio-app-networking`.
- iOS and Android network CI validators.
- Multi-agent read-only rereview focused on runtime lifecycle, real-backend cleanup, parity fixtures, and CI false-green risk.
