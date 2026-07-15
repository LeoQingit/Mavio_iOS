# Bound owned transport close recursion across canceled ready calls

Status: complete
Type: AFK
Priority: P2

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-owned-transport-close-stack-overflow.md`

## Problem

`OkHttpNetworkTransport.close()` cancels calls and immediately shuts down its
owned OkHttp Dispatcher executor. When a running call subsequently finishes,
OkHttp 4.12 promotes canceled ready calls onto the stopped executor. Each
rejection synchronously calls `Dispatcher.finished()`, which promotes and
rejects the next call on the same stack. A sufficiently deep ready queue can
therefore terminate the Dispatcher thread with `StackOverflowError` during
ordinary client teardown.

## Decision

Keep the owned Dispatcher executor accepting work while canceled calls drain.
Install a one-shot idle cleanup before cancellation, cancel the transport's
registered calls as today, call OkHttp `cancelAll()`, and shut the executor down
only after both ready and running call sets are empty. Borrowed clients retain
their existing ownership semantics, and `close()` remains non-blocking.

The regression seam is the owned transport `close()` lifecycle with an injected
test Dispatcher/executor. It must exercise real OkHttp promotion and rejection,
not a source-shape or hand-written queue surrogate.

## Acceptance criteria

- [x] A deterministic pre-fix test creates one admitted call plus a deep canceled
  ready queue and reproduces recursive rejection without leaking test work.
- [x] Closing the owned transport never overflows the stack and still terminates
  every registered request exactly once with cancellation.
- [x] The Dispatcher reaches zero ready/running calls and the owned executor is
  eventually shut down without blocking `close()` on network completion.
- [x] Empty and ordinary active-call close paths still shut owned resources;
  borrowed-client close still leaves its executor open.
- [x] Focused transport tests, required runtime gate, full module checks, and
  independent runtime reviews are GREEN.

## Exclusions

- No framework-level request-pressure cap or new public API.
- No OkHttp fork, reflection into its private ready queue, or dependency update.
- No change to timeout, retry, replay, progress, or response-body ownership.

## Evidence

- Independent real-Dispatcher probes reproduced the old recursion with
  `1 running + 7,999 ready` and `20,000 ready` calls; both stacks repeated
  `Dispatcher.finished -> promoteAndExecute -> AsyncCall.executeOn` until
  `StackOverflowError`.
- The retained regression uses `1 running + 63 ready` and deterministically
  fails the old order by asserting that a busy owned Dispatcher has not yet had
  its executor shut down. It does not depend on JVM stack size or intentionally
  overflow the test process.
- Owned close now installs a one-shot idle cleanup before cancellation, restores
  the prior idle callback, and shuts the executor only after queued and running
  counts are both zero. Borrowed clients remain untouched.
- `OkHttpTransportTest`: 103/103 GREEN. Authoritative required gate: 78/78
  GREEN. Full `check`: 691 tests, 0 failures/errors, 1 existing skip; coverage
  and critical-target gates GREEN.
- Independent production-concurrency, test-quality, and governance reviews
  reported zero remaining P0-P3 findings after the test fixture was simplified.
- Commits: Android module `d9098f6`; Android parent `7dcc4fb`.
- Report: `.superpowers/sdd/2026-07-15-android-owned-transport-close-stack-overflow-report.md`.
