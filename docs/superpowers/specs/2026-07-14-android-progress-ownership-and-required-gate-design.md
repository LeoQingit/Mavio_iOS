# Android Progress Ownership And Required-Gate Design

## Context

Android upload progress callbacks run asynchronously from response decoding and
401 handling. After transport success, the current attempt-scoped failure
handler can return while the logical request continues. A progress cancellation
or fatal error can therefore be recorded before a decoder/status/auth failure
but lose ownership of the logical `send`. In the 401 case, refresh load, token
commit, and replay can begin after an earlier progress cancellation.

The required-test gate also has two governance gaps:

- its smoke test checks a short hand-maintained subset rather than exactly
  mirroring the complete `requiredNetworkTests` map;
- three independently valuable runtime tests are present only in the broad
  suite, so mutations of those invariants leave the required gate green.

## Decisions

### Logical-send progress ownership

Use one first-failure arbitration state inside `UploadProgressMailbox`:

```text
TransportAttempt -> Open -> Progress(failure) | Ordinary -> Finished
```

The existing mailbox lock is the sole linearization mechanism for both
recording a progress callback failure and claiming an ordinary downstream
failure. This is necessary: using a second arbiter lock can let the decoder win
after the mailbox has already recorded progress failure but before its handler
has delivered that failure.

- `Progress` is absorbing and returns the exact recorded cancellation or fatal.
- `Ordinary` preserves the existing ordinary decoder/status/auth result.
- A late progress cancellation after `Ordinary` is consumed.
- A distinct late progress fatal after `Ordinary` is reported uncaught exactly
  once through the existing late-fatal reporter.
- Existing JVM-fatal and caller/ambient-cancellation precedence remains intact.

No observer, failure handler, continuation resume, uncaught handler, throw,
refresh operation, retry sleep, or transport call may execute while holding the
mailbox lock.

### Choreography

`MonotonicUploadProgress` exposes narrow wrappers over mailbox arbitration.
`EndpointPipeline` invokes them:

- immediately after successful transport return;
- before retry sleep and recursive retry;
- before force refresh or refresh-failure reporting;
- after refresh and before auth replay recursion;
- when decoder/status/auth handling is about to select an ordinary terminal
  failure;
- after successful decode and before final result commit.

Do not add an unconditional `awaitFailureCheckpoint()` after transport. Decode
must remain concurrent with progress delivery so an ordinary decoder failure
that wins first remains primary and a later distinct progress fatal remains an
uncaught report.

An internal suspend hook immediately after transport handoff is permitted only
as a deterministic test seam. No public API changes are allowed.

### Required-test governance

The smoke test must parse the complete literal test-name set from the
`requiredNetworkTests` map and compare it for exact set equality with an
independent complete expected set. It must fail for an omitted, extra, renamed,
or duplicate required identity.

Add these existing broad-suite invariants to the required map:

- `closed coordinated auth session rejects public refresh load before callback()`
- `closing coordinated auth session during public refresh load discards result exactly once()`
- `mid body disconnect does not retry non replayable post()`

The strongest new progress ownership regressions must also be mandatory.

## Rejected Alternatives

- **Serialize progress before decode:** changes the accepted inverse-order error
  contract and can block decoding behind user callback work.
- **Separate mailbox and arbiter locks:** cannot preserve first-recorded failure
  ordering during the record-to-handler-delivery window.
- **Put arbitration only in `NetworkClient`:** too late to prevent refresh,
  token commit, retry sleep, or replay side effects.
- **Extend OkHttp attempt ownership through decode/auth:** mixes attempt and
  logical-request lifetimes and gives transport policy ownership it should not
  have.

## Runtime Tests

Add deterministic real-OkHttp tests proving:

1. progress cancellation recorded before blocked decoder failure owns `send`;
2. progress fatal recorded before blocked decoder failure owns `send` exactly
   once and is not also reported uncaught;
3. the existing inverse-order decoder-primary/late-fatal behavior remains;
4. progress cancellation after upload 401 but before refresh prevents refresh
   load, commit, token mutation, and replay.

## Constraints

- Android runtime and governance only; iOS semantics are unchanged.
- No public API, worker, executor, queue, dependency, or blocking drain.
- Preserve all binding exclusions and accepted auth/retry policies.
- `OkHttpNetworkTransport.kt` remains unchanged.

## Acceptance

The work is complete when RED/GREEN evidence exists for both slices, each slice
passes independent review, the exact required mirror is enforced, focused and
full Android gates pass, and a final reviewer finds no unresolved P1/P2 issue in
the changed behavior.
