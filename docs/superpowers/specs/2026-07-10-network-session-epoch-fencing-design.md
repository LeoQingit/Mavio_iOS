# Network Session Epoch Fencing Design

## Goal

Prevent work that started for one app session from being retried, committed,
cleaned up, or delivered after that session has been replaced or retired. The
same behavior must hold on iOS and Android without adding endpoint policy or
app-facing network API.

This design covers session epoch cancellation and fencing only. It does not
cover the separately reviewed iOS response collector race, iOS logical
deadline enforcement, Android response-body backpressure, URL/host/path/baseURL
validation, GitHub configuration, TLS pinning policy, Gemini memory caps, or
retained HTTP error-body policy.

## Invariants

1. Every request issued through the production session-bearing client belongs
   to exactly one session epoch.
2. A request may refresh its token inside the same epoch, but may never move to
   another epoch.
3. Account switch, logout, terminal invalidation, and a new login attempt retire
   the current epoch before any new session work is admitted.
4. Retiring an epoch both requests cancellation and installs a hard fence.
   Cancellation is best effort; the fence is authoritative.
5. A retired request cannot start a transport attempt, commit refreshed state,
   clear session state, or deliver a result to its caller.
6. Session transitions do not wait for old work to drain. Old work may release
   resources asynchronously, but cannot affect the new epoch.
7. Session epoch and token/session generation are different concepts. Token
   refresh advances generation but not epoch.

## Ownership

The app networking layer owns one `SessionEpochController` per production auth
session composition. It is the sole source of truth for:

- the current epoch;
- whether request admission is open or transitioning;
- request leases registered to an epoch; and
- cancellation of work belonging to a retired epoch.

`UserCore` remains the token, user, login-required, and session-generation
store. It does not keep a second epoch. `AppAuthSessionCoordinator` and the app
facade share the same epoch controller.

The controller has only two admission states:

```text
open(epoch)
transitioning(nextEpoch)
```

Beginning a transition atomically changes `open(E)` to
`transitioning(E + 1)`, closes request admission, and detaches all leases for
`E`. Cancellation callbacks run outside the controller lock. New requests that
arrive while transitioning fail immediately with platform cancellation; they
are never queued and rebound to the next account.

After the app store has been cleared and a fresh refresh scope has been
installed, the controller changes to `open(E + 1)`.

## Core Integration

The core network module gains an internal/SPI request-epoch lease boundary.
Production app auth implements the provider. Existing custom auth integrations
that do not implement it retain current behavior.

The production `NetworkClient.send` obtains a lease before starting any request
through the session-bearing client, including unauthenticated login/bootstrap
requests and external GCS/Gemini uploads. The only exception is the explicit
retired-session sign-out operation described below.

Each lease provides:

- a stable epoch identity;
- synchronous active/current validation;
- installation of one cancellation action; and
- exactly-once finish/unregistration.

iOS executes epoch-bound pipeline work in an internal child `Task`. The lease
registers a cancellation handle before the task can pass the first pipeline
fence; the handle remembers cancellation if retirement races with task-handle
installation. Caller cancellation also cancels the child task.

Android registers the current request `Job` with the lease. Epoch retirement
cancels that job. Platform mechanisms differ, but observable behavior is the
same.

The pipeline validates the lease:

- at entry and after request snapshot work;
- after proactive refresh and request preparation;
- immediately before every transport attempt;
- before and after retry sleep;
- before 401 refresh/replay and HTTP/transport retry recursion;
- before refresh failure reporting or session cleanup;
- after response decoding; and
- immediately before returning a value or error-derived app state.

An invalid lease throws `CancellationError` on iOS and
`CancellationException` on Android. Epoch cancellation is logged as
cancellation, is not wrapped as unauthorized/request-failed, and does not
invoke refresh-failure handling for the retired session.

## Authentication Context

An auth access context is a coherent value: token, failure-report gate, and
session identity must come from the same app snapshot. Revalidation replaces
the whole context rather than replacing only its token.

Production failure-report gates bind both session epoch and session generation.
A current-token context also receives a bound gate; production terminal 401
handling must never fall back to an unbound, current-generation lookup.

The logical request keeps the epoch captured at admission. A token returned by
proactive refresh, forced 401 refresh, or current-token revalidation is usable
only if it still belongs to that epoch. Therefore:

- an A request cannot retry with B's token;
- an A refresh failure cannot fallback with A's token after B has opened;
- a B token cannot retain an A/C failure gate; and
- a late A 401 cannot clear B.

## Refresh Lifecycle

Ordinary token refresh stays inside the current epoch. A refresh load captures
both epoch and session generation. Commit is allowed only while both remain
current. A transition that races with load or commit either causes the old
commit to fail or clears a commit that completed first; no old token survives
the transition.

Retiring an epoch closes its `CoordinatedAuthSession`/refresh scope and creates
a fresh scope for the new epoch. The long-lived app coordinator remains the app
composition owner; closing one epoch is not the same as permanently closing the
entire coordinator/client.

Discard and failure cleanup are also epoch-bound. A stale cleanup is a no-op
apart from releasing its own staged data and reporting cancellation to its own
caller.

## Session Transitions

### Login Or Account Switch

`beginAuthSessionCommit()` begins a transition. It retires the previous epoch,
cancels old work, clears the old token and user, marks login-required, installs
a new refresh scope, opens the new epoch, and returns the existing captured
session-generation value used by `commitAuthSession`.

The public method signatures remain unchanged. A failed or cancelled login does
not restore the previous account. A successful auth response commits only if
the expected session generation and the currently open epoch still match.

### Terminal Invalidation

A terminal failure may transition to login-required only when its request lease
and failure gate still match the currently open epoch and generation. The
transition is idempotent. A late failure from a retired epoch only completes its
own cancellation path.

### Sign Out

Sign out is security-first:

1. Begin a transition and retire the local session.
2. Atomically capture and remove the retired token from the app store.
3. Cancel old requests and refresh work, then open the new login-required epoch.
4. Attempt the server sign-out once using an opaque
   `RetiredSessionAuthorization` returned by the transition.

The retired authorization is thread-safe, consumable at most once, and usable
only by the internal/SPI sign-out path. That path cannot refresh, retry, or 401
replay and cannot inject an arbitrary token into general requests.

A 2xx or 401 response completes sign-out. A network/server failure is returned
to the caller for presentation or telemetry, but local state is not rolled
back. A later login cannot be logged out by this request because it always uses
the retired token.

## Result And Resource Semantics

Epoch retirement is a cancellation winner. If a non-cooperative transport or
decoder returns after retirement, the result is discarded and the caller
receives platform cancellation. It cannot update app state or be delivered as a
successful response for the new session.

Lease completion is exactly once on success, ordinary failure, caller
cancellation, epoch cancellation, decoder failure, and setup failure. Finishing
a lease releases Task/Job/callback references. Upload and response resources
continue to use their existing ownership cleanup paths after task cancellation.

## Test Contract

Shared `session-epoch` fixtures cover platform-neutral decisions. Platform
behavior tests cover real cancellation and transport ownership.

Required behavior cases:

1. A request receives 503 or a transport failure, B opens before retry, and no
   B-authorized replay is sent.
2. A request receives 401, B opens before forced refresh/replay, and no B token
   is used for A's request.
3. A proactive A refresh fails after B opens, and no A fallback request is sent.
4. Same-epoch refresh rotates the token and permits the original request to
   continue.
5. Retirement cancels retry sleep, an in-flight real transport call, and an
   external upload.
6. A non-cooperative old operation returns success after retirement; the caller
   observes cancellation and no result is delivered.
7. Sign-out racing with same-session refresh leaves no local session.
8. Sign-out racing with B login never sends B's token and never clears B.
9. A late A 401 and a stale A/C failure gate cannot clear or preserve B
   incorrectly.
10. Refresh commit, discard, and failure cleanup reject a retired epoch.
11. Requests arriving while transitioning fail immediately rather than queueing.
12. Lease registries are empty after success, failure, caller cancellation, and
    epoch cancellation.

Tests follow vertical TDD slices: one failing end-to-end behavior, the minimum
dual-platform implementation for that behavior, then the next behavior. Tests
must use public app facades or the narrow internal/SPI seam and must not rely on
source-shape assertions for runtime guarantees.

## Compatibility And Scope

- No new endpoint policy or public app-facing network API.
- Existing app auth facade signatures remain source-compatible.
- Custom/core-only auth without the optional epoch SPI keeps existing behavior.
- iOS and Android share observable semantics while using native Task/Job
  cancellation mechanisms.
- Existing URL, remote CI/GitHub, TLS pinning, Gemini memory-cap, and retained
  error-body decisions remain unchanged.
