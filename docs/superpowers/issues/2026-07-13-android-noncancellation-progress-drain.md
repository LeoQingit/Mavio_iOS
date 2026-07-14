# Drain Accepted Android Progress Before Ordinary Failure

Status: complete

## What to build

Make ordinary non-cancellation upload failures deliver already accepted nonterminal progress before returning the failure, and make the one-shot waiter rejection regression deterministic.

## Acceptance criteria

- Decode/HTTP failure drains accepted progress without emitting terminal `1.0`.
- Cancellation and fatal-primary paths retain fast revoke and existing ownership.
- One transient waiter-dispatch rejection is deterministically exercised and recovered.
- Persistent rejecting dispatchers remain explicitly out of scope.
- Shared upload-progress fixtures pass under the full Android gate.

## Verification

- Deterministic waiter rejection, accepted-progress drain, terminal suppression, cancellation, fatal, and saturation controls passed.
- Both former full-gate callback-admission failures passed 20 forced repetitions after the stable-idle test barrier fix.
- Full `:mavio-network:test :mavio-network:check --rerun-tasks` passed.
- Independent review found no remaining P1/P2/P3 issues.
