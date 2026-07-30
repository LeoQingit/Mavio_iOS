# Preserve Android Transport Fatal During Progress Quiescence

Status: complete

## What to build

Preserve a response-collection JVM fatal when a blocked managed upload-progress callback later finishes with cancellation, while retaining the existing rule that progress cancellation may replace an ordinary socket failure.

## Acceptance criteria

- [x] The exact response-collection fatal reaches the awaiting caller.
- [x] A later managed progress cancellation does not replace or report that fatal.
- [x] Existing ordinary socket-failure versus progress-cancellation behavior remains unchanged.
- [x] Distinct late fatals retain exactly one caller or uncaught owner.

## Blocked by

None - can start immediately.

## Final-review ownership follow-up

- Candidate 2 was confirmed through public `NetworkClient.send`. RED expected one
  uncaught delivery of the distinct late managed-progress fatal but observed the
  same instance twice: once in transport arbitration and again in logical cleanup.
- The Candidate 1 cancellation follow-up was also confirmed. RED reported the
  selected fatal once, then retained that same instance ownerless in the managed
  mailbox after the blocked observer was released.
- GREEN makes `cancelAndAwait()` transfer its returned failure out of the mailbox.
  Cancellation installs a first-owner-wins fallback before reporting the selected
  fatal; that fallback consumes the same fatal by identity and reports only a
  distinct late fatal. Outer logical cleanup can no longer replace that owner.
- The two exact regressions passed together. A 10-test focused control bundle kept
  selected-fatal dominance, plain cancellation, socket-failure replacement,
  cancelled-caller fallback, and raw-progress ownership green.
- Complete focused classes passed with `OkHttpTransportTest` at 96 tests and
  `NetworkPipelineTest` at 209 tests, with 0 failures, errors, or skips.
- Independent re-review approved prompt caller cancellation, selected-fatal
  exactly-once ownership, same-instance suppression, distinct late-fatal
  reporting, mailbox release, and internal-only API surface.
- Final fresh Android module gate executed 597 tests with one existing skip and
  zero failures; required tests, JaCoCo verification, and critical coverage
  targets passed.
