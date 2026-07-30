Status: complete
Label: complete

## What to build

Ensure Android OkHttp response callback fatal `Throwable` paths resume the suspended caller and clean active-call bookkeeping instead of letting callback threads die.

## Acceptance criteria

- [x] A synthetic fatal `Error` thrown while collecting a response body reaches the caller.
- [x] The call does not hang until coroutine timeout.
- [x] Active call cleanup still happens on fatal callback failure.
- [x] Existing OkHttp close/cancel/response tests pass.

## Blocked by

None - can start immediately.

## Completion notes

- Added an OkHttp transport regression test where a synthetic `ResponseBody.source().read` throws a fatal `Error`.
- Changed response callback exception handling to catch `Throwable`, preserve `Error` and `CancellationException` identity, and keep ordinary exceptions mapped through `NetworkError.RequestFailed`.
- Focused OkHttp transport tests pass, including fatal response-body collection, close races, and response-body cancellation.

## Verification

- RED: the new fatal response-body read test previously timed out instead of receiving the synthetic `FatalReadError`.
- GREEN: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.fatal throwable during response body collection reaches caller' --tests 'com.mavio.network.OkHttpTransportTest.closing after call registration prevents enqueue' --tests 'com.mavio.network.OkHttpTransportTest.closing after final closed check prevents enqueue' --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection' --rerun-tasks` passed.
- Regression: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" MAVIO_NETWORK_CONTRACT_FIXTURES="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.networkContractFixtures="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" -Dmavio.requireExternalContractFixtures=true :mavio-network:check :mavio-app-networking:test` passed.
- Runtime review agent: PASS, no P0/P1/P2 findings; noted only a residual low risk that fatal read body-close is guaranteed by `response.use` rather than a dedicated assertion.
