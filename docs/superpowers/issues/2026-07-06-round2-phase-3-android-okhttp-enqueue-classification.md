Status: complete
Label: complete

## What to build

Fix Android OkHttp transport enqueue setup failure handling so ordinary synchronous exceptions are not converted into transport-close cancellation and fatal JVM errors unregister active calls before escaping.

## Acceptance criteria

- [x] Synchronous enqueue setup `Exception` surfaces as the expected transport/request failure, not `CancellationException("Network transport is closed.")`.
- [x] Fatal enqueue setup `Error` escapes unchanged.
- [x] Active call registry is cleaned when enqueue setup throws.
- [x] Existing close/cancel behavior remains unchanged.

## Blocked by

None - can start immediately.
