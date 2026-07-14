# Keep upload progress observers off transport-critical execution

Status: complete

## What to build

On both platforms, deliver upload progress without executing caller code on the transport write or delegate-critical thread while preserving ordering, coalescing, terminal delivery, and cancellation cleanup.

## Acceptance criteria

- [x] A blocking progress observer does not block transport body production or delegate progress handling.
- [x] Progress remains ordered and terminal `1.0` is emitted exactly once on success.
- [x] Queued observer work is released or suppressed after cancellation and failure.

## Blocked by

None - can start immediately.
