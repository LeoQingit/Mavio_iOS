## What to build

Align Android direct `ResponseDecoder.decode` cancellation behavior with iOS by unwrapping `NetworkError` values that represent cancellation.

## Acceptance criteria

- [ ] Direct decoder tests cover `NetworkError.RequestFailed(CancellationException)`.
- [ ] Direct decoder tests cover `NetworkError.DecodingFailed(CancellationException)`.
- [ ] Both cases throw `CancellationException`.
- [ ] Non-cancellation `NetworkError` behavior is unchanged.

## Blocked by

None - can start immediately.

