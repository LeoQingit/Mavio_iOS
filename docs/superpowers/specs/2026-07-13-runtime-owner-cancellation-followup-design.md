# Runtime Owner And Cancellation Follow-up Design

Status: approved

## Goal

Close five verified runtime races without changing public API, accepted auth fallback policy, retry behavior, or the existing close/write linearization contract.

## Design Principles

- Ambient authorization and reentrancy context must be valid only for the exact owner that created it.
- Once waiter ownership transfers into a refresh flight, exactly one cleanup path must remove it.
- A request cancelled before invocation must not admit auth preparation or transport.
- A login commit that crossed its authorized write boundary and updated `UserCore` must report success when close follows; a newer login still supersedes it.
- Use identity tokens and existing lifecycle locks. Do not introduce a generic capability framework or new public types.
- The existing opt-in one-argument Android authorization API remains source-compatible but fails closed; a target-aware overload is additive under the same unstable integration opt-in.

## Android Semantics

### Commit authorization ownership

`TokenRefreshCommitAuthorization` carries the exact `AuthSessionRefreshLoading` target used to create the flight. The target-aware `authorizes` overload succeeds only when the refresh ID, failure-report gate, and target object identity all match. The legacy one-argument overload is deprecated and fails closed because it cannot prove receiver identity. A closed built-in or custom auth session cannot borrow authorization from another session, even when both results use the same refresh ID.

The production app auth adapter must pass the exact `CoordinatedAuthSession` associated with the refresh callback when it validates this authorization. A close that follows low-level commit authorization may not turn a successful token write into an outer stale-commit failure.

### Waiter cancellation ownership

`TokenRefreshFlight.value` installs its cancellation cleanup before the initial flight-mutex acquisition. Cancellation during that acquisition removes the waiter non-cancellably, re-evaluates no-waiter task cancellation, and preserves unobserved fatal propagation. The outer `refreshFlight` cleanup remains responsible only for cancellation before control enters `value`.

### Reentrant drain ownership

`CurrentFlightContext` carries an opaque coordinator identity in addition to the flight. `closeAndDrain` bypasses `closeCompletion.await()` only when the ambient identity belongs to that exact coordinator. Lower-level exact-flight self-wait avoidance remains unchanged.

## iOS Semantics

### Pre-cancelled request admission

The caller cancellation handler is installed before the epoch child start latch opens. Cancellation also cancels the child and opens the latch, so an already-cancelled caller cannot leave an unstructured child suspended. The child must observe cancellation before auth preparation or transport.

### Login commit result

Lifecycle authorization continues to linearize close versus write-boundary entry. Close cleanup removes a pending login commit only when its authorization has not entered the write boundary. An entered commit remains discoverable until `commitAuthSession` finishes, so a successful `UserCore` write returns `true`. Transition-driven supersession by a newer login continues to clear the old pending commit unconditionally and returns `false`.

## Error And Compatibility Constraints

- Preserve fatal `Error`/throwable identity and existing cleanup aggregation.
- Preserve same-coordinator reentrant close behavior and avoid self-deadlock.
- Preserve terminal cleanup, session generation, epoch fencing, and newer-login protection.
- Do not modify URL validation, retry policy, timeout policy, logging, TLS, upload limits, or other deferred topics.
- Add no dependencies and no stable app-facing API. The only API increment is the target-aware overload on the existing `@MavioNetworkInternalApi` authorization type.

## Verification

Each defect receives a deterministic regression test that is observed RED before production code changes and GREEN afterward. Android tests cover foreign-session authorization, cancellation while entering `value`, no-caller commit/fatal retention, and foreign-coordinator drain. iOS tests cover a pre-cancelled epoch-provider request with zero auth/transport admission and close-after-write login result consistency. Focused tests are followed by complete network module/package gates and independent code review.
