# Network Runtime Audit Remediation Design

## Scope

This batch fixes the one P1 and six P2 runtime defects confirmed by the
2026-07-14 multi-agent audit. The iOS and Android implementations must preserve
their stable app-facing APIs and continue to expose the same observable network
semantics. Public integration SPI may gain a target-aware overload where needed
to make an existing capability safe; legacy value-only authorization must fail
closed.

The batch does not address the two downgraded P3 findings: empty JWT session
commit and mutable borrowed-file upload lifetime documentation. It also leaves
all previously accepted deferrals unchanged, including URL/host/path/baseURL
input defenses, hard callback/decode deadlines, JSON replay re-encoding,
reflection/logging privacy surfaces, Gemini memory caps, proactive-refresh
amplification, TLS pinning policy, terminal error-body privacy, growing-upload
snapshot limits, old-refresh transport overlap, retired sign-out EOF handling,
and GitHub/remote CI configuration.

## Chosen Approach

Use narrow internal contract repairs rather than new endpoint policy types or a
framework-wide ownership redesign. Each fix has one deterministic regression,
changes only the component that violates the existing contract, and preserves
current retry budgets, cancellation precedence, response limits, and public
endpoint behavior outside the failing case.

## Runtime Semantics

### iOS refresh commit target identity

A refresh commit capability authorizes one exact refresh result and one exact
`AuthSessionRefreshLoading` target. Matching `refreshID` values from different
session objects are insufficient. The capability stores a non-retaining opaque
target identity and exposes a target-aware SPI authorization check matching the
Android contract. The legacy value-only authorization check remains source
compatible but fails closed.

`CoordinatedAuthSession` and the app-owned auth adapter must pass their exact
receiving session when validating a commit. A same-session commit that crossed
the existing authorization boundary may still finish after close. A foreign
session with the same `refreshID` must reject the commit and must not invoke its
commit callback. Nil-`refreshID` open-session behavior remains unchanged.

### Accepted HTTP status response bodies

An HTTP status declared acceptable by an endpoint is successful endpoint
output, even when that status would otherwise be eligible for auth handling or
HTTP retry. On both platforms, acceptable statuses are excluded from response
body policies used only for retry, terminal auth failure, and bounded diagnostic
retention. Their bodies use the endpoint's normal response limit and are
delivered in full to `rawData` or the configured decoder.

An accepted `401`, `429`, or `503` is not retried, refreshed, terminally
invalidated, or truncated to the 256 KiB diagnostic limit. Unacceptable
responses retain the existing bounded diagnostic and retry behavior.

### Android mid-body disconnect retry

OkHttp's HTTP/1 fixed-length `ProtocolException("unexpected end of stream")`
is a transient transport failure for replay-eligible endpoints. Classification
is limited to this native failure shape; unrelated protocol errors remain
terminal. The failure consumes the existing shared attempt and timeout budgets,
uses the existing backoff, and never enables replay for an endpoint that is not
already replay-safe.

### Android upload progress across transport retry

Per-attempt transport cleanup must wait for already accepted progress work and
observe callback failure without stopping the logical request's progress
mailbox. A later retry reuses that live logical mailbox, preserves monotonicity,
and emits exactly one terminal `1.0` after committed success.

Destructive mailbox operations remain reserved for logical cancellation,
terminal failure, or final disposal. Existing callback cancellation/fatal
ownership continues to prevent a later retry when it wins before the retry
boundary.

### Android scoped auth-session ownership

Every `CoordinatedAuthSession` has explicit coordinator ownership. The public
constructor owns its private coordinator; the advanced `scoped` factory borrows
the shared coordinator. Internal/testing construction must choose ownership
explicitly rather than infer it from default arguments.

Closing an owned session closes the whole coordinator. Closing a borrowed
session closes only its `TokenRefreshScope`; `closeAndDrain` waits only for that
scope. Both paths remain idempotent. Closing one borrowed session must not stop
refresh work in sibling scopes.

### Android refresh cancellation publication

`TokenRefreshCoordinator.refresh` performs required waiter and flight-map
cleanup in `NonCancellable` context, then checks the caller context again before
publishing a successful result. Cancellation during cleanup therefore returns
native `CancellationException`. A commit that already crossed its durable
boundary is not rolled back; only publication to the canceled waiter is
suppressed.

### iOS diagnostic scanner complexity

`BackendErrorSummaryStreamScanner` tracks captured scalar count incrementally.
Appending a scalar performs O(1) limit checking and preserves the current 4,096
scalar field cap, escape decoding, 1 MiB scan budget, and `code`/`msg` extraction
semantics. Parsing remains synchronous and streaming; this task does not add an
executor hop or change delegate ordering.

## TDD And Verification

Every runtime change follows red-green-refactor and keeps the failing test in
the permanent suite:

- iOS: two sessions with equal refresh IDs prove that a foreign task-local
  capability cannot commit into the closed target, while the originating
  same-session close-authorized commit still succeeds.
- iOS and Android: an accepted 503 with a 300 KiB body returns all bytes, performs
  one request, and remains decodable when the closing JSON syntax lies after
  256 KiB.
- Android: a truncated fixed-length HTTP/1 response followed by a complete
  response retries exactly once and returns the complete second body.
- Android: a replay-safe upload whose first transport attempt resets and whose
  second attempt succeeds preserves progress and emits exactly one terminal
  `1.0`.
- Android: closing one borrowed scoped session through both `close` variants
  leaves a sibling scope able to refresh; owned-session close remains global.
- Android: cancellation while post-result waiter cleanup is blocked prevents
  code after `refresh()` from running.
- iOS: long captured keys and values preserve functional parsing, while a
  source/operation invariant prevents repeated `unicodeScalars.count` in the
  scalar hot path.

Focused tests run at each red and green step. After integration, run the full
iOS package tests, iOS app network tests, Android network/app tests and checks,
required runtime registries, local contract validators, and independent
multi-agent code review. Known out-of-scope coverage and checkout-pin failures
must be reported separately rather than represented as regressions in this
batch.
