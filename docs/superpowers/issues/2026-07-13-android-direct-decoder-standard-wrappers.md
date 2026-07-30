# Preserve Fatal And Cancellation Through Android Decoder Wrappers

Status: complete

## What to build

Make direct public response decoding recognize standard transparent JVM wrappers containing cancellation or fatal errors before producing `DecodingFailed`.

## Acceptance criteria

- `CompletionException`, `ExecutionException`, and `InvocationTargetException` preserve nested cancellation/fatal identity.
- Ordinary wrapped domain errors remain `DecodingFailed`.
- Existing cause/suppressed fatal dominance remains intact.

## Verification

- RED: six wrapper/identity cases produced `DecodingFailed` instead of exact cancellation/fatal identity.
- GREEN: `ResponseDecoderTest` passed 26 tests with no failures.
- A negative test proves arbitrary `IllegalStateException(cancellation)` is not traversed.
