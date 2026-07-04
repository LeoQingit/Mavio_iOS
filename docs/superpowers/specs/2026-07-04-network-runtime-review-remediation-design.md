# Network Runtime Review Remediation Design

## Scope

This remediation addresses the 2026-07-04 multi-agent review batch for the dual iOS/Android network framework. It focuses on runtime behavior parity, CI signal reliability, cleanup determinism, and test coverage. URL, host, path, and baseURL input-defense backlog items remain explicitly deferred.

## Decisions

- Keep public API changes out unless an issue already requires human API review.
- Treat P1 runtime behavior as mandatory: timeout classification must not become cancellation, and terminal upload progress must be terminal in observable order.
- Treat CI as fail-closed for required configuration, but do not pretend a pinned Android ref can verify unpublished Android changes. The local code can validate shape; release governance must advance the pin.
- Prefer behavior tests and existing shared fixtures over source-shape assertions where practical.
- Keep iOS and Android semantics aligned when both platforms have the same failure mode. If only one platform is affected, document why.

## Remediation Slices

1. Android transport cancellation and fatal-error correctness.
2. iOS queued upload progress terminal ordering.
3. CI checkout and cross-repo pin validation hardening.
4. Retry budget and backend diagnostic summary follow-up.
5. Real-backend cleanup/secret/test signal hardening.
6. Fixture/schema/test coverage and documentation drift cleanup.

## Verification

Targeted unit tests must run for each touched runtime area. CI/script changes must be covered by local validators or shell syntax checks. Final review uses subagents focused on spec compliance, code quality, and parity drift.
