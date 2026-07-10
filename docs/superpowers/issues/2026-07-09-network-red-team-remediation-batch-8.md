Status: complete

# Network Red Team Remediation Batch 8

## What to build

Resolve the latest P2/P3 red-team findings across iOS and Android network runtime, app auth invalidation, CI trust gates, and test-signal quality.

## Acceptance criteria

- [x] iOS upload progress contract is internally consistent and the full MavioNetwork SwiftPM package test suite is not red from the initial `0.0` behavior.
- [x] Android network CI validates remote branch protection and required check source binding for Android repositories.
- [x] Android early supply-chain validator steps use hardened shell and are covered by the CI config validator.
- [x] Android terminal auth invalidation has a default observable login-required signal aligned with iOS app-layer semantics.
- [x] iOS and Android required app-networking tests are not satisfiable by broad file-level source-token checks alone.
- [x] iOS raw URLSession early-cancel behavior has a behavioral regression test or a tighter non-spoofable guard.
- [x] Android retry HTTP status pipeline tests assert body/upload payload preservation.
- [x] Android terminal oversized 401 auth failure reports refresh failure before surfacing response-size failure.

## Verification

- `swift test --package-path Packages/MavioNetwork`
- `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testDelegateBackedSessionTaskCreationRequiresManagedOwner`
- `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testContentViewBodyUsesSessionStateToSelectRenderedBranch -quiet`
- `git diff --check` in `mavio_ios`
- `git diff --check` in `mavio_android`
- `bash Scripts/verify-branch-protection-tests.sh`
- `MAVIO_IOS_LOCAL_REPO=/Users/leoqin/Developer/Mavio/mavio_ios MAVIO_REQUIRE_IOS_LOCAL_REPO=1 JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" bash Scripts/validate-network-ci-config-tests.sh`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.configured shared forwards session invalidation handler when protected token is missing' --tests 'com.mavio.app.networking.MavioAPIClientTest.default shared production auth exposes login required without a custom invalidation handler'`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.user core login reset marks login required until a new token is stored' --tests 'com.mavio.app.networking.MavioAPIClientTest.default shared production auth exposes login required without a custom invalidation handler' --tests 'com.mavio.app.networking.AppNetworkingGradleSmokeTest' :mavio-app-networking:requiredAppNetworkingTests`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:check`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest' --tests 'com.mavio.network.NetworkPipelineTest.replayed 401 still enforces endpoint body limit and reports refresh failure once' --tests 'com.mavio.network.NetworkPipelineTest.replayed terminal 401 enforces endpoint body limit instead of diagnostic cap'`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload data HTTP 503 retry preserves real transport payload' --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest'`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.replay safe request body HTTP 503 retry preserves real transport payload' --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload data HTTP 503 retry preserves real transport payload' --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload file HTTP 503 retry preserves real transport snapshot payload'`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.terminal 401 after exhausted transport retry budget reports refresh failure once'`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict --rerun-tasks :mavio-network:check`
- `JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppNetworkingGradleSmokeTest' --tests 'com.mavio.app.networking.MavioAPIClientTest.default production auth wiring marks login required after terminal refresh failure' --tests 'com.mavio.app.networking.MavioAPIClientTest.default shared production auth exposes login required without a custom invalidation handler' :mavio-app-networking:requiredAppNetworkingTests`

Note: full iOS/Android validators can still fail at their dirty-tree guards while this batch is uncommitted; that is expected and verifies the guards are active.

## Blocked by

None - can start immediately.
