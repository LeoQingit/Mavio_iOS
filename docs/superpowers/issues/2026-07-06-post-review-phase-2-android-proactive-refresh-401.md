Status: complete
Label: complete

## What to build

Ensure Android protected endpoint terminal 401 remains the surfaced failure when a request used a fallback token after proactive refresh failed with a network error.

## Acceptance criteria

- [x] Fallback-token request that reaches backend 401 throws `NetworkError.Unauthorized`, not the earlier proactive refresh `RequestFailed`.
- [x] Auth refresh cleanup is reported exactly once.
- [x] Fatal refresh failures and cancellation semantics remain unchanged.

## Verification

- Red test: `./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.fallback token terminal 401 after proactive network failure throws unauthorized'`.
- Green test: `./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest'`.

## Blocked by

None - can start immediately.
