# Android Terminal Progress Cancellation Arbitration

Status: complete

## What to build

Once terminal upload progress has been admitted and `1.0` delivery has started,
preserve committed success instead of allowing later caller cancellation to replace
the result with `CancellationException`.

## Acceptance criteria

- [x] Cancellation before terminal admission emits no `1.0` and remains cancellation.
- [x] Cancellation after terminal admission cannot replace committed success.
- [x] A blocked terminal callback still prevents the successful request from returning.
- [x] Terminal callback fatal ownership remains exactly once.
- [x] No new worker, queue, dispatcher, or public API is added.

## Completion notes

- RED: a mailbox-local latch paused execution after the old `ensureActive()` check and before terminal admission. Cancelling there preserved `CancellationException` but still emitted `1.0`, failing the no-terminal-progress assertion deterministically.
- GREEN: terminal admission now runs through the public `CancellableContinuation.resume(value, onCancellation)` state transition before entering the mailbox-owned `NonCancellable` delivery wait. Coroutines 1.9.0 marks the token-returning `tryResume`/`completeResume` APIs internal, so the stable resume overload provides the same cancellation-versus-resumption arbitration without `InternalCoroutinesApi`.
- The focused eight-test bundle passed pre-admission cancellation, post-admission decoded success, terminal observer cancellation and fatal ownership, transient worker saturation, decoder-boundary cancellation, and epoch retirement on both sides of terminal admission.

## Files

- `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
