# Android Final Runtime And Governance Follow-up Design

Date: 2026-07-15
Status: approved

## Context

The final six-agent review of Android network head `198bec1` found four actionable P2 gaps after duplicate reports were collapsed:

1. A progress fatal selected by the logical-send mailbox can be replaced by a later caller, epoch, retry-sleep, decoder, or transport-quiescence cancellation.
2. Under two-worker progress saturation, terminal fallback can execute inline from an unconfined continuation inside OkHttp `onResponse`, retaining a per-host dispatcher slot while user code blocks.
3. The required-runtime source guard accepts a duplicate `continuation.resume(Unit)` in the state-waiter helper.
4. Strict release dependency verification records the macOS AAPT2 artifact but not the Linux artifact used by the supported Ubuntu build environment.

The Android parent gitlink still points at `af97bce`; advancing it is an already-planned integration step rather than a fifth design defect.

## Scope

This follow-up changes only Android runtime progress arbitration, terminal fallback overload behavior, required-test governance, release dependency verification, and the parent gitlink. iOS remains the observable parity reference where applicable, but no iOS mechanism change is required.

All binding exclusions in the parent implementation plan remain unchanged.

## Decision 1: Preserve An Already-Selected Progress Fatal

Once the mailbox has atomically selected `LogicalSendOwner.Progress(fatal)`, a later cancellation must not replace it. This applies at both ownership boundaries:

- After transport handoff, the outer `NetworkClient.send` and direct `EndpointPipeline.send` catch funnels consult the selected progress fatal before accepting a caught cancellation.
- During an OkHttp attempt, cancellation while waiting for progress quiescence preserves a fatal already selected as the attempt result instead of reporting it uncaught and returning cancellation.

The change is deliberately narrow. A fatal carried directly by the caught error retains the existing highest precedence. A cancellation that wins before any progress fatal is selected remains native cancellation. Existing progress-cancellation versus ordinary-failure semantics remain unchanged.

Deterministic tests must establish both orderings:

- progress fatal selected during retry sleep, then caller or epoch cancellation;
- progress fatal selected as the transport-attempt result, then cancellation during quiescence.

Each test asserts exact fatal identity, zero duplicate uncaught delivery, and the existing inverse-order cancellation behavior.

## Decision 2: Bounded Terminal Fallback With Fail-Open Overload

Progress callbacks are auxiliary observation. They must not hold an OkHttp callback slot, create an unbounded queue, or turn a completed server operation into a logical request failure.

Terminal fallback therefore uses a dedicated bounded non-transport lane:

- Normal progress continues to use the existing two-worker, zero-capacity executor.
- A mailbox rejected by the normal executor may submit its successful terminal callback to a fallback executor with exactly two daemon workers and an eight-task `ArrayBlockingQueue`.
- Submission never uses caller-runs behavior. User code therefore never executes inside OkHttp `onResponse`, including for `Dispatchers.Unconfined` callers.
- If both fallback workers and all eight queue slots are occupied, terminal progress is dropped and the business response remains successful. No suspended waiter or callback is added to an overflow structure.
- Cancellation or request failure still emits no terminal value. A terminal callback that is accepted by the fallback lane is awaited and its fatal/cancellation behavior keeps the existing ownership rules.
- Shutdown is process-lifetime daemon infrastructure, matching the existing progress executor; no public close API or per-request thread is added.

This intentionally narrows the prior terminal guarantee: successful requests receive terminal `1.0` exactly once when either normal delivery or bounded fallback admission succeeds. Extreme fallback overload is explicitly best-effort so availability and bounded memory dominate telemetry completeness.

The Android network contract and the completed saturation-policy issue must be updated to record this overload rule.

Tests must saturate the two normal workers, use a real same-host OkHttp harness with `Dispatchers.Unconfined`, and prove accepted terminal callbacks run outside `onResponse`. A separate bounded-capacity test must occupy both fallback workers and all eight queue slots, then prove the eleventh concurrent fallback is dropped without growing the queue, blocking transport, or failing the business response.

## Decision 3: Exact Resume Marker

The required-runtime smoke guard must require exactly one `continuation.resume(Unit)` inside `resumeStateWaiter(...)`, in addition to excluding `completeResume` and `RejectedExecutionException`.

A mutation test must insert a second resume call and observe the smoke guard fail. The independent 69-identity class/display-name mirror, bootstrap include, and all existing mutation probes remain unchanged unless new runtime regressions are promoted; any promoted identity must be added to both the live map and independent mirror in the same task.

## Decision 4: Cross-Host AAPT2 Verification

Linux is a supported build host because repository CI runs on Ubuntu. Strict dependency verification must therefore record exact SHA-256 entries for both:

- `aapt2-9.2.1-15009934-osx.jar`
- `aapt2-9.2.1-15009934-linux.jar`

The Linux checksum must be obtained from the official Google Maven artifact and independently compared with the downloaded bytes. The POM checksum remains shared. Windows is not added because no supported Windows build host is documented.

The production validator receives a focused fail-closed assertion for the supported AAPT2 classifiers, with a RED fixture lacking Linux and GREEN fixtures containing both exact artifact names. Existing generic metadata tests remain valid.

Release evidence must include strict macOS `assembleRelease`. Linux evidence should use an actual Linux process or CI-equivalent container when available; if the local machine cannot provide one, exact official-artifact checksum verification plus the fail-closed validator is recorded without claiming a Linux assembly run.

## Integration And Review

Implementation is sequential where files overlap:

1. progress-fatal cancellation precedence;
2. bounded terminal fallback;
3. exact marker and required identities;
4. Linux dependency verification;
5. parent gitlink advance, clean-checkout gates, issue closure, and final re-review.

Every runtime task follows RED-GREEN TDD and receives an independent task review. The final parent commit must record the final nested network head, not an intermediate revision. Full Android network/app checks, strict release assembly, relevant iOS parity gates, four-repository diff checks, and a final multi-agent review are required before closure.

## Non-Goals

- No public API is added.
- No iOS runtime change is made.
- No unbounded callback or continuation queue is introduced.
- No server-success response is converted into failure solely because progress fallback is overloaded.
- No GitHub or remote CI configuration is changed.
- No binding exclusion from the parent plan is reopened.
