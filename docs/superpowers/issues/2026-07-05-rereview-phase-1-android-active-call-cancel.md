# Rereview Phase 1: Android Active Call Pre-Enqueue Cancellation

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-runtime-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-runtime-hardening.md`

## What to build

Ensure Android `OkHttpNetworkTransport` removes stale calls when completion happens after active-call registration but before `Call.enqueue()`.

## Acceptance criteria

- [x] A failing test reproduces the registered-before-enqueue active-call retention leak.
- [x] The transport unregisters the pre-enqueue call on that path.
- [x] Focused `OkHttpTransportTest` passes.
- [x] No URL/host/path/baseURL input-defense behavior changes.

## Completion notes

- Added a deterministic regression test for the completed-after-registration branch.
- `OkHttpNetworkTransport.enqueueCallIfOpen` now removes the call from `activeCalls` before returning from that pre-enqueue completion path.
- Verified with `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest' --rerun-tasks`.
- Spec and code-quality review agents approved the final Task 1 diff.

## Blocked by

None - can start immediately.
