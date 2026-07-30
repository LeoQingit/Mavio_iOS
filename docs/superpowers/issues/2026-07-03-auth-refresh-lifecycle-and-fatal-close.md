# Auth refresh lifecycle and fatal close semantics should be explicit

Status: complete

## What to build

Auth refresh coordination should not swallow fatal close failures, and any remaining public API lifecycle asymmetry should be tracked explicitly rather than hidden as an undocumented convention.

## Acceptance criteria

- [x] Android fire-and-forget close no longer hides fatal VM-style failures behind broad `runCatching`.
- [x] Focused auth tests or a documented testability note cover the fatal close path.
- [x] iOS auth refresh close/cancel symmetry is recorded as a HITL public API decision because `NetworkClient.close()` is synchronous while `CoordinatedAuthSession` and `TokenRefreshCoordinator` are actors.

## Verification

- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.token refresh close does not swallow fatal drain failures' --tests 'com.mavio.network.TokenRefreshCoordinatorTest.fatal discard error during close and drain escapes' --tests 'com.mavio.network.TokenRefreshCoordinatorTest.close returns while commit-started refresh drains in background'`

## Blocked by

Android fatal close is complete. iOS public lifecycle symmetry remains blocked by HITL API decision.
