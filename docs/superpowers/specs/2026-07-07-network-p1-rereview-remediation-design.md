# Network P1 Rereview Remediation Design

Date: 2026-07-07
Status: Approved for implementation planning

## Scope

This design covers the P0/P1 findings confirmed by the July 7 follow-up multi-agent review. It intentionally excludes URL, host, path, and baseURL input-defense work.

The goal is to restore trustworthy release gates and close the confirmed runtime parity regressions without widening public API surface unnecessarily.

## Decisions

### 1. Branch protection and required checks

PR required checks must only include jobs that run automatically for PRs. The cross-platform real-backend gate remains a release/HITL gate, not a PR-required context, because it depends on secrets, devices, and external services.

Code changes will update branch-protection verification so it checks only automatic PR contexts for required-check enforcement. Real-backend verification will remain explicit in release scripts/docs. The actual GitHub branch protection setting requires human or authenticated repository-owner action.

### 2. iOS nil refreshID commit behavior

iOS must match the Android behavior already accepted for `refreshID == null`: public/basic refresh results without a refresh ID can commit through the normal open-session path, while ID-backed refresh results continue to require the stronger commit authorization loop.

This preserves the public `AuthSessionRefreshResult(accessToken:)` default while keeping app-owned staged refresh commits protected.

### 3. Android upload read timeout parity

Android upload timeout profiles must extend `readTimeout` as well as `writeTimeout` and `callTimeout`.

- `UploadOptimized`: read/write 120s, call 600s.
- `LargeFileUploadOptimized`: read/write 300s, call 3600s.
- Default requests stay at 60s read/write/call.

Tests will inspect the per-call OkHttp client timeout values rather than waiting in real time.

### 4. Android critical coverage target presence

The Android critical coverage gate must fail closed if an expected critical class family does not match compiled classes or JaCoCo XML counters. Per-class thresholds alone are insufficient because zero-match patterns can silently disappear from verification.

Add a verification task that enumerates expected coverage target patterns and fails with a missing-target list before treating coverage as passing.

### 5. Android pin and dirty-tree reconciliation

Android fixes must land in source control before iOS cross-repo CI can be considered meaningful. The final flow is:

1. Commit `mavio-network`.
2. Commit the Android root gitlink and root changes.
3. Update iOS `.github/network-ci/android-ref.txt` to the Android root commit.
4. Validate that local sibling state and the pinned ref are not drifting.

Issues must not be marked done until the relevant source-controlled commit/pin is present.

### 6. Real-backend gate false-green cleanup

Real-backend lifecycle tests may remain opt-in, but pure configuration and fail-closed tests must not be skipped by `MAVIO_RUN_REAL_BACKEND_TESTS`.

iOS will split configuration tests out of the skipped lifecycle class. Android will keep normal unit tests lightweight, but release-gate paths must fail when real-backend support, env, or execution signal is missing.

### 7. Gemini memory-backed upload hard cap

No hard cap is added in this batch. This remains an accepted risk/P2 follow-up because the prior product decision was to document memory-backed Gemini upload overloads as small-payload APIs and prefer file-backed overloads for large uploads.

## Testing Strategy

- Use TDD for runtime behavior changes.
- Add deterministic tests for nil `refreshID`, Android upload timeout configuration, and coverage target presence.
- Use script/validator negative tests for branch protection and real-backend gate behavior.
- Avoid real-time waiting where introspection or injected hooks can prove behavior.

## Out of Scope

- URL/host/path/baseURL input defense.
- Enabling GitHub branch protection directly without repository-owner credentials.
- Adding Gemini memory-backed upload hard caps.
- Reworking public endpoint APIs beyond the confirmed behavior fixes.
