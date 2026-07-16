# Runtime Remediation Batch Design

Date: 2026-07-16

Status: Approved

## Objective

Resolve the verified iOS and Android network runtime defects and guardrail gaps
from the post-outcome audit without widening the public API, weakening the
existing session-epoch contract, or reopening explicitly deferred product
policies.

The implementation must preserve cross-platform behavioral parity while using
platform-native synchronization and transport mechanisms.

## Fixed Baseline

- iOS root: `c07695a75db5925a85db5ca12f75bfab4e1c0113`
- iOS network package: `f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71`
- Android root: `3df06eb34284edc5d7b960b012d6958cac7b67ba`
- Android network module: `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8`

The 18 pre-existing modified iOS issue/plan documents are user-owned and must
not be reverted, reformatted, staged, or otherwise changed by this batch.

## Binding Exclusions

This batch does not change:

- URL, host, path, or base URL input defenses.
- Hard wall-clock deadlines for arbitrary callbacks or decode work.
- JSON body encoding on replay.
- DTO, resumable URL, endpoint string representation, or other privacy logging
  hardening.
- Gemini memory-backed upload limits.
- Proactive refresh amplification during transport retry.
- TLS pinning beyond system trust.
- The 256 KiB HTTP error-body retention policy.
- Growing uploads that cross the 2 GiB snapshot limit after admission.
- Synchronous stopping of an old iOS refresh transport before opening a new
  epoch.
- Retired sign-out response-body draining to EOF.
- GitHub, remote CI, or Android GitHub configuration.
- AppNetworkEnvironmentProvider coverage.
- Defenses that exist only for unrealistic client-side request volumes.

## Verified Disposition

### Production P1

1. Android refresh-scope retirement state is stored on a scope shared across
   coordinators, so one coordinator can retire another coordinator's lane and
   report drain completion before its callback finishes.
2. Android OkHttp can deliver a pre-callback non-`IOException` throwable to the
   caller and then rethrow the same throwable uncaught on the Dispatcher
   thread.
3. Login commit has no explicit caller-cancellation admission boundary. The
   approved policy makes pre-admission cancellation win and makes the admitted
   store write durable.

### P1 Guardrails

1. Both Android required-test tasks can become `NO-SOURCE` and exit
   successfully when expected test output is absent.
2. Dual-platform transition-first tests can false-green when the worker has not
   reached the contested boundary before the negative assertion.
3. Android's inherited committed-outcome recovery branch lacks a direct
   regression.
4. Android sign-out/new-login tests use wall-clock response delays instead of a
   deterministic release barrier.

### Production P2

1. iOS cancelled login retirement can publish a usable pending commit
   generation.
2. iOS raw refresh-scope close is not terminal for the exact coordinator/scope
   pair.
3. Both clients report closed-client failure ahead of a pre-existing caller
   cancellation.
4. Android `NetworkClient.closeAndDrain()` can publish global completion from a
   live reentrant callback before the owned auth drain is complete.
5. Android coordinator close can lose an ordinary commit failure when the
   current flight is skipped to avoid self-wait.
6. Android refresh retry can invoke the loader again after the loader closed the
   coordinator or scope.
7. Android can trust a stale escaped current-flight context and falsely satisfy
   a later global drain.
8. Android replay snapshot markers use `Files.writeString/readString`, which
   are unavailable on supported Android API 26 through 36.0 without NIO
   core-library desugaring.
9. Android expected upload size is rejected after initial `0.0` progress while
   iOS rejects before progress.
10. OkHttp HTTP/2 coalescing can internally replay a `421` request outside the
    Mavio replay policy and shared attempt budget.
11. Owned OkHttp close can evict before an HTTP/2 connection becomes idle and
    never evict it again, retaining the socket until keep-alive expiry.
12. Retired sign-out lacks the approved post-transport cancellation commit
    boundary.

### Coverage And Governance P2

1. The iOS required-test validator mirror is stale and biased toward deleted
   tests.
2. iOS lacks a direct inherited committed ordinary-failure regression.
3. iOS lacks a production-wrapper terminal-progress transition control.
4. Android's exhausted-retry terminal-401 test does not assert identity of the
   terminal attempt's failure-report gate.

### Not Production Defects

- Upload progress finalization after request outcome commit is intentional.
  Add the missing iOS control; do not move callbacks inside the request epoch.
- Unforced 429/503 retry intentionally reacquires the whole auth context. The
  terminal attempt's gate owns terminal reporting. Add Android gate-identity
  coverage; do not carry an earlier standalone gate.
- The owned HTTP/2 close item and the separately reported five-minute socket
  retention item are one defect and receive one implementation and regression.

## Design

### 1. Coordinator-Local Scope Lifecycle

`TokenRefreshScope` remains an immutable identity. Terminal state belongs to
the exact `(coordinator, scope)` pair.

Android moves scope retirement, close completion, retired-flight identity, and
failure aggregation into coordinator-local persistent state keyed by scope.
iOS records terminal scope state in its coordinator actor. Closing a scope:

- Closes admission before observing or cancelling the current flight.
- Allows an already admitted commit boundary to finish.
- Prevents later join, replacement, or fresh-flight admission on that pair.
- Does not poison the same scope value used by another coordinator.
- Makes repeated close calls join the same final completion and failure.

### 2. Reentrant Close And Retry

A live exact-flight callback may avoid waiting on itself, but that local escape
is provisional. It must not publish client-global or coordinator-global drain
completion.

- `NetworkClient` publishes its shared drain only from the coordinator's final
  completion, never from the immediate return of a reentrant close call.
- The skipped flight's ordinary commit/discard failure is folded into final
  lifecycle aggregation. Fatal failure remains dominant and preserves existing
  suppression ordering.
- Reentrant context is accepted only when coordinator identity, scope identity,
  flight identity, and live-flight registration all still match.
- Before each refresh retry admission, the coordinator rechecks global and
  scoped open state. Closing inside a loader prevents attempts two and three.

### 3. Login Retirement And Commit Admission

Login retirement and login token commit have separate boundaries.

#### Begin login

Retiring the old session, advancing the epoch, and opening the replacement lane
are durable once performed. If the initiating caller is cancelled before the
new commit generation is published:

- Do not roll back retirement or the new epoch.
- Revoke the exact pending commit authorization.
- iOS throws `CancellationError` internally and the facade maps it to reserved
  generation `0`.
- Android must prove that same-coroutine code after the call does not receive a
  generation.

#### Commit login

After exact generation and epoch validation, define one store-write admission
checkpoint:

- Cancellation before admission wins, writes no token, and revokes the exact
  pending authorization.
- iOS keeps its nonthrowing facade result and returns `false`.
- Android reports native `CancellationException` before admission.
- Passing admission makes token mutation, generation mutation, pending-state
  consumption, and authorization finalization non-cancellable and exactly
  once.
- Close and newer-login supersession retain their existing authority.

### 4. Public Cancellation Precedence

At public `send` and explicit refresh admission, an already-cancelled caller is
rejected with native cancellation before closed-client validation. No auth,
epoch lease, preparation, progress, or transport work is admitted.

Retired sign-out preserves consume-first semantics:

1. Consume the one-shot authorization.
2. Return immediately for tokenless authorization as today.
3. For token-bearing authorization, check pre-existing cancellation before
   closed-client validation.
4. Execute transport.
5. Resolve the transport result without publishing it.
6. Preserve an exact platform-fatal failure as dominant; it is not a
   recoverable request outcome and is never rewritten as cancellation.
7. For an accepted response, HTTP failure, or ordinary transport failure,
   perform one cancellation checkpoint.
8. Cancellation visible at that checkpoint wins. Passing it commits the exact
   accepted `2xx`/`401` result or ordinary failure, which later cancellation
   cannot rewrite.

Local sign-out and authorization consumption never roll back.

### 5. Android OkHttp Boundaries

#### Throwable ownership

Install one private outermost application interceptor around both owned and
borrowed effective clients. It leaves `IOException` unchanged and wraps any
other throwable in a private callback-deliverable `IOException`. The Mavio
mapper unwraps only that private type:

- Fatal and cancellation identity is preserved for the caller.
- Ordinary throwable becomes one `NetworkError.RequestFailed` with its cause.
- OkHttp sees only the `IOException` callback path and does not independently
  rethrow the same throwable.
- A derived borrowed client continues sharing its dispatcher, connection pool,
  and cache; Mavio does not acquire ownership of them.

#### HTTP/2 421 replay

Prevent OkHttp's internal 421 follow-up from retransmitting a Mavio body. The
response must return to `EndpointPipeline`, where the existing endpoint replay
rule and shared attempt budget are authoritative. Retry-disabled and
non-replayable endpoints must produce one wire request.

#### Owned close

Owned transport close cancels dispatcher calls, shuts down its executor under
the existing drain contract, and performs a final connection-pool eviction
after calls release their allocations. Borrowed clients, dispatchers, pools,
and caches are never closed or evicted by Mavio.

### 6. Android Upload Preflight

- Replace snapshot marker `Files.writeString/readString` with explicit UTF-8
  `Files.write` and `Files.readAllBytes`, both available from API 26. Do not add
  NIO desugaring for two marker operations.
- Validate file existence, regular-file status, readability, and exact expected
  size before admitting progress `0.0` or transport. A failed preflight emits no
  progress and matches iOS semantics.
- Preserve the existing replay snapshot protocol and file-backed payload
  behavior.

### 7. Deterministic Guardrails

- Required Android test tasks must fail in configuration/execution when their
  expected test source/class inventory is empty. `NO-SOURCE` is a failure for
  these named tasks.
- Transition-first tests use an explicit hook or barrier proving the worker has
  reached the contested boundary before transition. Negative assertions may
  not substitute a short timeout for that handshake.
- Sign-out/new-login ordering tests release transport through an explicit
  barrier, not a wall-clock response delay.
- Add direct tests for inherited committed success and ordinary failure,
  terminal progress after outcome commit, and terminal-attempt gate identity.
- Update exact required-test registries and iOS validator mirrors in the same
  task as each new sentinel.

## Delivery Phases

0. **Validator prerequisite:** repair the pre-existing iOS required-test mirror
   drift (`G2-A`) before any phase adds a new iOS required identity. This is a
   governance prerequisite only; it does not reclassify or reorder the runtime
   defect priorities below. `G2-A` is the sole owner of the baseline mirror
   repair.
1. **P1 production:** login commit admission, Android coordinator-local scope
   lifecycle, Android OkHttp throwable ownership.
2. **P1 guardrails:** Android fail-closed required tasks and deterministic
   dual-platform transition/recovery tests.
3. **Auth and close P2:** platform-independent iOS and Android slices, followed
   by parity review.
4. **Transport and upload P2:** Android transport/upload slices plus mirrored
   retired sign-out cancellation semantics.
5. **Coverage and governance:** remaining mirror updates, full local gates, and
   a multi-agent whole-project review.

Within a phase, iOS and Android may execute concurrently when their write sets
do not overlap. Android coordinator changes that share
`TokenRefreshCoordinator.kt` execute sequentially.

## Verification Standard

Every behavior change follows RED, GREEN, REFACTOR:

1. Add a deterministic regression and run it against current production code.
2. Record the expected failure caused by the missing behavior.
3. Implement the smallest production change.
4. Run the focused test and neighboring suite.
5. Update required-test inventories/mirrors in the same task.
6. Obtain an independent spec-compliance and code-quality review.

After all phases, run the iOS package/app gates, Android network/app/gate tasks,
cross-platform fixture checks, and a final multi-agent runtime review. Explicit
environmental exclusions must be reported rather than represented as passing.
