# iOS terminal HTTP cancellation precedence

Status: complete
Priority: P2

## What to build

Make direct public `NetworkClient` calls without an epoch-lease provider preserve caller cancellation when cancellation arrives after terminal HTTP/backend classification but before the classified error is published.

## Acceptance criteria

- [ ] A deterministic public `send` regression cancels a no-provider request during terminal failure classification and observes `CancellationError`.
- [ ] The already-classified HTTP/backend error remains authoritative when the caller is active.
- [ ] Lease-backed request behavior and admitted auth cleanup behavior remain unchanged.
- [ ] Focused iOS package tests pass.

## Blocked by

None - can start immediately.

## Resolution

- Added an internal task-local classification hook for deterministic testing.
- Direct callers now recheck task cancellation after terminal classification and before publishing the classified error.
- Active-caller HTTP/backend classification and epoch-lease behavior remain unchanged.

## Verification

- The regression failed with the backend error before the fix and passed with `CancellationError` afterward.
- Six focused cancellation, classification, and lease-arbitration controls passed.
- Independent task review found no issues.
