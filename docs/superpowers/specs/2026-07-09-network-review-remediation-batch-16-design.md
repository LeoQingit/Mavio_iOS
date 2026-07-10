# Network Review Remediation Batch 16 Design

## Goal

Close the latest accepted network review findings while preserving the explicit deferrals for URL input defense, Gemini memory-backed hard caps, production TLS pinning, HTTP retained-body policy implementation, and transport retry proactive-refresh amplification implementation.

## Approach

This batch is a narrow hardening pass. It does not introduce new framework-level public network primitives beyond Android matching iOS's existing app-level sign-out behavior. Runtime behavior changes are limited to local-session cleanup on Android sign-out and stricter fixture test validation.

## Android Sign-Out Parity

Android will gain a high-level `MavioAPIClient.signOut()` app API. It will capture the current `UserCore` session generation, send `MavioAuthApi.signOut()`, tolerate an already-unauthorized server session, then clear the local session only if that captured generation is still current. This mirrors iOS and prevents stale sign-out completion from clearing a newer login.

The test surface will verify success, already-unauthorized, and newer-login preservation through `MavioAPIClient`, not only through lower-level endpoint construction.

## Fixture Schema Parity

iOS already rejects unknown fixture envelope and case fields, and now rejects known one-level nested object keys. This batch will extend iOS validation recursively so deeper metadata objects are also fail-closed.

Android will gain equivalent fixture schema validation in its test loader. The validation will be test-support code only and will cover envelope keys, case keys, nested objects, and arrays of nested objects. This keeps shared fixtures from drifting silently on one platform.

## CI Trust Roots

`Tools/MavioBackendSmoke` is part of the network unit gate and dirty-tree trust surface, so it must be covered by CODEOWNERS and branch-protection verification. The local validators will require that coverage.

iOS cross-repo workflows already validate the Android wrapper before running pinned Android tests. They will also run Android's dependency-verification validator before Gradle execution, and the iOS validator will require the step and ordering.

## Docs And Governance

Review docs will stop implying that full validators are green while the current workspace is dirty or cross-repo pins are stale. Batch-15 will remain complete for its targeted implementation, but will state the validator caveat explicitly.

The two user-deferred items that are not canonical backlog entries yet, transport retry proactive-refresh amplification and HTTP retained-body policy, will get explicit accepted-risk/deferred-policy issue records. Existing canonical statuses will be normalized without claiming unfinished implementation is complete.

## Verification

Targeted tests:
- Android app-networking sign-out tests.
- Android fixture loader tests.
- iOS fixture loader tests.
- iOS CI validator syntax/self-checks, expected to reach dirty-tree guard in the current workspace.
- Android validator tests where available, expected to surface existing pin drift if full validator is run.

Full clean validator success is not claimed until the dirty worktree and cross-repo pin drift are resolved.
