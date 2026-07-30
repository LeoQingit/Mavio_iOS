## What to build

Align Android direct `ResponseDecoder.decode` cancellation behavior with iOS by unwrapping `NetworkError` values that represent cancellation.

Status: complete
Label: complete

## Acceptance criteria

- [x] Direct decoder tests cover `NetworkError.RequestFailed(CancellationException)`.
- [x] Direct decoder tests cover `NetworkError.DecodingFailed(CancellationException)`.
- [x] Both cases throw `CancellationException`.
- [x] Non-cancellation `NetworkError` behavior is unchanged.

## Completion notes

- `ResponseDecoder.decode` now uses the shared `networkCancellationExceptionOrNull()` classifier for caught `NetworkError` values before preserving non-cancellation `NetworkError` behavior.
- Added direct decoder tests for `RequestFailed(CancellationException)` and `DecodingFailed(CancellationException)`.
- Verified focused decoder/pipeline tests and full `./gradlew :mavio-network:test`.

## Blocked by

None - can start immediately.
