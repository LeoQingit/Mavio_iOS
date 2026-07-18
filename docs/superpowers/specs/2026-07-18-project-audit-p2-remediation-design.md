# Project Audit P2 Remediation Design

Status: approved

Date: 2026-07-18

## Goal

Close the four adjudicated P2 findings from the 2026-07-18 full-project
multi-agent audit without changing public API or the established iOS/Android
authentication policy.

## Scope

This batch fixes:

1. Android borrowed-scope refresh drain returning before a claimed fatal waiter
   outcome is published.
2. Android direct refresh demoting a JVM fatal nested inside a
   `CancellationException`.
3. Android sign-out retirement coverage relying on a wall-clock response delay
   and lacking an exact required-test identity.
4. iOS local package test and package coverage evidence accepting an ambient,
   self-authenticated non-canonical contract fixture tree.

The audit's binding exclusions remain out of scope. No public network API,
endpoint behavior, retry budget, auth fallback policy, URL validation policy,
or shared contract fixture content changes in this batch.

## Android Refresh Failure Ownership

Pending waiter settlement and unobserved fatal state must carry the owning
`TokenRefreshScope` and flight identifier. The coordinator may retain these as
private records; no public type changes are permitted.

A borrowed scope drain must:

- wait only for pending waiter settlements owned by that scope;
- consume and report only fatal and ordinary drain failures owned by that
  scope;
- preserve exact fatal object identity;
- never wait for or throw a sibling scope's failure;
- remove a consumed failure so a later global drain does not report it again.

Global drain continues to wait for and aggregate every remaining record. Its
existing first-failure and suppressed-failure behavior remains unchanged.

The deterministic regression must reuse the existing waiter-cleanup,
fatal-publication, and lifecycle-removal barriers. It must prove that scoped
drain remains incomplete after lifecycle removal but before fatal publication,
then throws the exact fatal after publication. A sibling-scope control must
prove isolation.

## Android Fatal-First Classification

The dedicated `CancellationException` branch in refresh loading must apply
`fatalErrorOrNull()` before rethrowing cancellation. A fatal found anywhere in
the cancellation's cause or suppressed graph wins and is thrown by exact
identity.

A plain `CancellationException` remains exact cancellation, runs the loader
once, and is not reported again by close/drain. Tests cover both cause and
suppressed fatal placement through direct coordinator refresh and the
coordinated auth-session entry point.

## Android Sign-Out Guardrail

The pre-response local-retirement regression must use
`SignOutResponseBarrierDispatcher`: wait for `requestArrived`, assert the token
is absent and login is required while `releaseResponse` is still closed, then
release transport and await sign-out.

The exact test identity must be added to `requiredAppNetworkingTests`.
Android-local smoke-test inventory that describes the required set must be
updated in the same task. The iOS validator mirror is updated by the iOS
governance task so the parallel write sets remain disjoint. No duration
increase or negative timeout is an acceptable substitute for the barrier.

## iOS Canonical Fixture Evidence

`phase_ios_package_tests` and `phase_ios_package_coverage` must locally bind and
export:

```bash
MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures"
```

The binding must cover the primary SwiftPM invocation and every exact required
test/list invocation called from the phase. It must override an ambient spoof
without leaking the variable after the phase returns. The fixture loader keeps
its override support for direct developer and cross-repository test use.

The local validator must execute each phase with a spoofed ambient fixture
path and a fake `swift` executable, then assert every invocation observes the
canonical repository path. Static source-shape checks alone are insufficient.

## Delivery

Implementation is split into three independent TDD tasks:

1. Android refresh ownership and fatal-first classification in
   `mavio-network`.
2. Android deterministic sign-out guardrail and Android-local required
   inventory in `mavio-app-networking`.
3. iOS canonical fixture binding and validator mutation probe. Update an
   Android required-identity mirror only if the validator actually owns one;
   none exists at the approved baseline.

Tasks 1 and 2 may run concurrently only if their Android write sets remain
disjoint. Task 3 runs concurrently with both Android tasks. Each task requires
RED evidence, minimal GREEN implementation, focused tests, and a fresh
task-scoped review before integration verification.

## Acceptance

- The scoped-drain regression fails before the runtime fix and passes after it.
- Cause- and suppressed-nested fatal tests fail before classification repair
  and pass after it; plain cancellation remains unchanged.
- The sign-out sentinel is barrier-driven and exact-required.
- Spoofed local iOS package and coverage fixture environments are replaced by
  the canonical path in every SwiftPM subprocess.
- Focused Android and iOS validator tests pass.
- Broader affected module tests and local gates pass without modifying any
  binding exclusion.
