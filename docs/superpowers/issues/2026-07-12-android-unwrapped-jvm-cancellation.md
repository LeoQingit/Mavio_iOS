# Preserve cancellation through standard JVM wrappers

Status: complete

## What to build

Classify cancellation wrapped by standard JVM asynchronous and reflection wrappers as cancellation throughout Android refresh handling.

## Acceptance criteria

- [x] `CompletionException`, `ExecutionException`, and `InvocationTargetException` wrapped cancellation is recognized.
- [x] Wrapped cancellation does not retry refresh, clear the session, or request login.
- [x] Non-cancellation wrapper causes preserve their existing classification.

## Blocked by

None - can start immediately.
