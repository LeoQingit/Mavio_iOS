Status: complete

# Android Reactive 401 Coordinated Refresh Local Failure

## Problem

Android reactive 401 handling could surface a coordinated refresh-stage local exception, such as a parsing/state failure, instead of matching the iOS endpoint behavior: report refresh failure once and return the original terminal unauthorized response.

## Scope

- Keep proactive refresh fallback behavior unchanged.
- Keep cancellation propagation unchanged.
- Do not touch URL/host/path/baseURL input-defense work.

## Acceptance Criteria

- [x] Reactive 401 `ForceRefresh` with `TokenRefreshFlightError(stage=Refresh, underlying=non-NetworkError)` reports refresh failure once.
- [x] The caller receives `NetworkError.Unauthorized` from the original 401 response, not the local refresh exception.
- [x] Proactive coordinated refresh fallback tests still pass.
- [x] Full `:mavio-network:test` passes.

## Verification

- RED: `./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.coordinated force refresh local failure after 401 reports and throws unauthorized'` failed before implementation because `IllegalStateException` escaped.
- GREEN: the same focused test passed after handling this reactive refresh failure path.
- Regression: focused adjacent auth refresh tests passed.
- Regression: `./gradlew :mavio-network:test` passed.
