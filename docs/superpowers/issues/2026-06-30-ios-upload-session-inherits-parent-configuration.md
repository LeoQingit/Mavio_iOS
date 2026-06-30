# iOS Upload Session Inherits Parent Configuration

Status: complete

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, T1.

Spec: `docs/superpowers/specs/2026-06-30-ios-upload-session-inherits-parent-configuration-design.md`

Plan: `docs/superpowers/plans/2026-06-30-ios-upload-session-inherits-parent-configuration.md`

## What to build

Make iOS per-upload URLSession instances inherit the parent managed session's runtime policy while still applying the upload timeout profile selected by the endpoint.

## Acceptance criteria

- [x] Dedicated upload sessions preserve parent URL protocol classes.
- [x] Dedicated upload sessions preserve parent connectivity, cellular, expensive, constrained, TLS, cache, cookie, and service-type policy.
- [x] Dedicated upload sessions still apply the upload profile request/resource timeouts.
- [x] Dedicated upload sessions are still invalidated with `finishTasksAndInvalidate()`.
- [x] Focused iOS package tests pass.

## Blocked by

None - can start immediately.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadSessionInheritsParentConfigurationAndAppliesUploadTimeouts` failed with parent-policy mismatch assertions before implementation.
- GREEN focused: same command passed after `makeUploadSession(configuration:)` inherited parent session policy and re-applied upload timeouts.
- GREEN regression: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests` passed, 158 tests.

## Completion notes

- `URLSessionNetworkSession.makeUploadSession(configuration:)` now copies parent URLSession policy values into the dedicated upload session.
- Upload timeout values still come from the endpoint-selected upload profile.
- Existing source-shape coverage continues to require `finishTasksAndInvalidate()` cleanup for dedicated upload sessions.
