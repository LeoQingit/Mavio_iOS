# Runtime Audit Remediation Design

Date: 2026-07-11

## Goal

Close the accepted runtime findings from the post-session-epoch full-project audit while preserving the existing iOS/Android contract, ownership rules, and deliberately deferred product policies.

## Invariants

- A request epoch lease belongs to exactly one provider. Nested work may inherit only a lease issued by the same provider.
- Account switch, sign-out, close, or relogin prevents old work from sending, committing, notifying, or returning into the new session.
- A successful result and cancellation have one linearization point. Terminal upload progress is emitted only after success wins.
- Refresh commit fatal errors are never hidden by cancellation. Nonfatal commit failure may still preserve cancellation-first semantics.
- Public mutable byte inputs are copied once at the ownership boundary; framework-owned bytes move through internal transport paths without repeated full copies.
- Request logical deadlines include snapshotting, proactive refresh, first transport, retry sleeps, and later attempts.

## Accepted Runtime Changes

1. Bind task/coroutine epoch context to provider identity and revalidate iOS child-task results after await.
2. Make iOS auth-transition waiters cancellation-aware and fence every destructive transition before execution.
3. Revoke pending login commits on close, suppress stale invalidation notifications, and return `false` from superseded iOS login commits.
4. Preserve fatal JVM errors when Android commit completion races cancellation; immediately retire never-started scoped refresh flights.
5. Arbitrate terminal progress with final result delivery on both platforms.
6. Include all pre-transport work in the iOS logical deadline, release cancelled iOS snapshot reservations, align Android snapshot creation predicates, and make huge finite iOS timeout conversion total.
7. Transfer owned response/request byte arrays through Android internals without repeated copies while retaining public defensive-copy behavior.
8. Document the iOS `Data(bytesNoCopy:)` immutability obligation without adding an unconditional upload copy.
9. Recognize bounded Foundation underlying cancellation, bound completed refresh-commit IDs, and publicly expose iOS scoped auth-session `close()`.

## Explicit Non-Goals

- URL, host, path, or baseURL input-defense changes.
- GitHub or CI configuration changes.
- TLS pinning policy changes.
- Gemini memory-backed upload hard caps.
- Changes to the 256 KiB retained HTTP error-body policy.
- Changes to `NetworkError.DecodingFailed` cause exposure.
- Upload connectivity semantic convergence beyond the existing documented policy.
- A public iOS `closeAndDrain()` API.

## Closed Review Item

The reported iOS decoding-failure status omission is already fixed: failure events carry `response.statusCode`, and a regression test asserts it. No duplicate status field will be added to `NetworkFailureObservation`.
