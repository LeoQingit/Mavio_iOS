# Rereview Phase 2: iOS Auth Generation-Aware Commit

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-runtime-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-runtime-hardening.md`

## What to build

Align iOS app auth commit semantics with Android by making refreshed-token writes conditional on the current `UserCore` session generation.

## Acceptance criteria

- [x] A failing test proves a staged refresh cannot write a token after session cleanup/replacement.
- [x] `UserCore` exposes generation-aware conditional token update.
- [x] `AppAuthSessionCoordinator` captures store generation before loading and rejects stale commits.
- [x] Focused iOS auth wiring tests pass.
- [x] No URL/host/path/baseURL input-defense behavior changes.

## Completion notes

- Added external-session-change and loader-in-flight stale refresh commit coverage.
- `UserCore` now has an internal session generation and conditional token update.
- `AppAuthSessionCoordinator` stages the store generation captured before refresh loading, then commits only if the generation still matches.
- Verified with `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests`.
- Spec and code-quality review agents approved the final Task 2 diff.

## Blocked by

None - can start immediately.
