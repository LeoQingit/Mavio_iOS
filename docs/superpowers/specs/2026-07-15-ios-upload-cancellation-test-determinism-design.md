# iOS Upload Cancellation Test Determinism Design

## Problem

`testURLSessionUploadWithProgressCancellationAfterUploadReturnDoesNotEmitFinalProgress`
uses a blocked `MainActor` as though it stopped the nonisolated
`URLSessionNetworkSession.collectedUpload` continuation. It does not. After the
collector resumes, that continuation may run on the generic executor, pass the
existing cancellation check, emit terminal progress, and complete before the
test calls `cancel()`. Both the passing and failing schedules are legal, so the
test is nondeterministic even though production cancellation semantics are
correct.

## Decision

Replace the impossible executor assumption with an observable URL loading
boundary. The URL protocol already delivers response headers and body, then
pauses before `urlProtocolDidFinishLoading`. The test will wait for that pause,
cancel the upload task, release the protocol, and assert `CancellationError`
with no terminal `1.0`.

Rename the test to
`testURLSessionUploadCancellationAfterResponseBodyBeforeCompletionDoesNotEmitFinalProgress`
so its name states the boundary it actually proves. Remove
`MainActorBlockingGate` when it has no remaining callers and update historical
documentation that names the old test.

## Constraints

- Do not change `URLSessionNetworkSession`, `ResponseBodyLimitCollector`,
  `URLSessionDelegateRouter`, or `UploadProgressReporter` production behavior.
- Do not add a TaskLocal, global hook, constructor parameter, delay, sleep, or
  test-only production API.
- Keep the real managed URLSession and URLProtocol integration path.
- Cancellation must happen after response headers and body are delivered but
  before URLProtocol reports completion.
- The test must assert native `CancellationError` and absence of exact terminal
  progress `1.0`.
- Existing successful-upload and earlier-cancellation controls must remain
  green.

## Verification

The historical full-package failure is the RED for the synchronization defect.
After rewriting the test, temporarily remove the test's `uploadTask.cancel()`
call only as a local mutation: releasing the protocol must then make the test
fail deterministically by returning success and recording terminal progress
`1.0`. Restore the cancellation call before committing, then require the
focused test repeatedly, the adjacent upload tests, the full package, required
filters, backend smoke, and dedicated Simulator gates to pass.
