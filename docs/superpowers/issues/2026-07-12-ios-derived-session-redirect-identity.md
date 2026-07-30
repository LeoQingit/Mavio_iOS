# iOS Derived Session Redirect Identity

Status: complete

## What to build

Key rejected-redirect body-discard ownership by session plus task identity so
concurrent derived upload sessions cannot consume each other's state.

## Acceptance criteria

- [x] Equal task identifiers from different sessions remain independent.
- [x] A rejected redirect discards only its own response body exactly once.
- [x] Accepted redirects and parent-session behavior remain unchanged.
- [x] State is released after consumption and session invalidation.

## Implementation

- Rejected redirect ownership is keyed by the non-retaining URL session identity plus task identifier.
- The router consumes discard state with the callback's session and task.
- Consumption removes one marker; session invalidation removes all remaining markers for that session.

## TDD evidence

- RED: `testRejectedRedirectDiscardIsScopedToSessionAndTaskIdentity` showed a task in a second session consuming the first session's marker, leaving the first task unable to consume it.
- GREEN: equal task identifiers in separate sessions remain independent and the owning task consumes its marker exactly once.
- RED: `testRejectedRedirectDiscardIsReleasedWhenSessionBecomesInvalid` found the marker still consumable after invalidation.
- GREEN: invalidation releases the session's marker.
- Existing derived-upload redirect coverage remains green.
- `NetworkPipelineTests`: 264 tests, 0 failures.
- Full `swift test`: 621 tests, 0 failures.

## Files

- `mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift`
- `mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionDelegateRouter.swift`
- `mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

## Blocked by

None.
