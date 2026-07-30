# Missing-token cleanup swallows late caller cancellation

Status: complete
Priority: P2

## Problem

When a protected request is cancelled after missing-token cleanup has been admitted, both app coordinators can return `invalidRequest` instead of native cancellation. The admitted login-required transition must still complete.

## Acceptance Criteria

- iOS returns `CancellationError`; Android returns `CancellationException`.
- Admitted cleanup still leaves the captured session generation login-required.
- Pre-admission cancellation remains state-neutral.
- Internally thrown cleanup cancellation with an active caller remains attached to `invalidRequest`.
- Focused and module verification pass.

## Resolution

- Both public clients now arbitrate the specific missing-token failure against epoch self-retirement without overriding real caller cancellation.
- Cleanup publication waits for aggregate finalization and remains generation-, close-, and admission-bound.
- Nested same-session requests share non-resource retirement evidence; foreign providers, active leases, and no-provider requests cannot consume the failure.
- Android aligns `ForceRefresh`, close/finalizer/drain, fatal-error, and session-write semantics with the iOS observable contract.
- Review follow-ups closed request-lifetime retention, provider-identity reuse, cleanup-exception aggregation, commit-set locking, and close-stage failure aggregation gaps.

## Verification

- iOS package: `640` tests passed with zero failures.
- iOS Simulator `NetworkWiringTests`: `181` tests passed with zero failures.
- Android `:mavio-network:test :mavio-network:check --rerun-tasks`: passed, including required tests and coverage gates.
- Android `:mavio-app-networking:test :mavio-app-networking:check --rerun-tasks`: passed, including required tests and coverage gates.
- `git diff --check` passed in both roots and both network package/module repositories.
