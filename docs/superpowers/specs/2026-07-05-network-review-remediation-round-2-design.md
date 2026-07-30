# Network Review Remediation Round 2 Design

## Context

Eight read-only subagents reviewed the current iOS and Android network worktrees after the previous remediation round. The review found no Critical issues, but it identified CI fail-open gaps, app facade drift, upload replay snapshot parity gaps, and a few runtime edge cases that should be fixed before this branch is considered ready.

This remediation intentionally stays inside framework runtime behavior, CI enforcement, parity, testing, and documentation. URL, host, path, and baseURL input-defense work remains out of scope for this round.

## Goals

- Make the real-backend secret configuration tests part of the normal iOS network gate.
- Make Android Gradle gate validation fail closed when shell control operators or disabled conditional steps can hide failures.
- Align app-facing auth session seeding semantics between Android and iOS without moving app state into the core network package.
- Align upload-file replay snapshot semantics so both platforms reject source files that change during snapshot capture.
- Reduce upload snapshot local residue risk through deterministic cleanup and startup/cache cleanup hooks.
- Keep retry and close/drain behavior bounded and race-resistant.
- Reconcile docs and issue metadata so later agents do not re-open already resolved decisions.

## Non-Goals

- Do not implement new URL, host, path, or baseURL input validators.
- Do not add TLS pins without official production and backup pin material.
- Do not create broad public retry-policy APIs.
- Do not refactor the network stack beyond the files needed for these fixes.
- Do not chase cross-repo pin-only commits indefinitely. Cross-repo pins should target the latest substantive counterpart commit, and docs should explain that policy.

## Approach

Use conservative parity-preserving changes:

- CI validators should parse workflow structure and reject disabled or failure-masked gate steps.
- Tests should be behavior-first and should fail on the current implementation before production code changes.
- iOS app facade should expose a seed hook equivalent to Android `MavioAPIClient.commitAuthSession(...)`, backed by `UserCore`, while the core network package remains app-state agnostic.
- iOS upload-file replay snapshot should copy and verify source identity around the copy, matching Android's "changed while snapshotting" failure behavior.
- Snapshot temporary files should be placed under a predictable prefix and cleaned both on request completion and by an explicit startup/cache cleanup path.
- Android retry budget should be logical-request scoped across HTTP-status retry, transport retry, and 401 replay.
- Android app auth `closeAndDrain()` should allow a refresh commit that has already begun to drain rather than invalidating it mid-flight.

## Phases

1. CI/test gate hardening.
2. App auth seed facade parity.
3. Upload-file replay snapshot parity and cleanup.
4. Retry budget and drain race fixes.
5. P3 docs, fixtures, and metadata cleanup.
6. Full verification and subagent review.

## Acceptance Criteria

- iOS unit network gate includes `RealBackendConfigurationTests`.
- iOS CI validator rejects skipped or non-blocking gate-bearing run steps.
- Android Gradle validator rejects `|| true`, trailing `; true`, and conditional gate steps.
- iOS app facade exposes an app-facing auth seed hook equivalent to Android's current hook.
- iOS and Android both reject replay-safe upload files that change while snapshotting.
- Snapshot temp files have deterministic cleanup coverage.
- Android retry attempt budget is not reset by 401 replay.
- Android app auth close/drain allows already-started commit work to finish or fail consistently with documented semantics.
- All new behavior has focused tests and existing network gates still pass.
