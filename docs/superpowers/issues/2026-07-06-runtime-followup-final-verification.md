## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Status: complete

Run focused and broad verification for this runtime follow-up batch, then dispatch read-only multi-agent review over both platform projects.

## Acceptance criteria

- [x] Focused tests for Android response ownership, iOS auth cleanup, Android retained-body equality, and Android source audits pass.
- [x] Broader iOS and Android network gates pass where the local environment supports them.
- [x] Multi-agent final review reports no unresolved P0/P1/P2 introduced by this batch.
- [x] Remaining HITL blockers are listed as human-owned rather than code-complete.

## Verification notes

- Android focused response ownership: `:mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.canceling before queued response body collection starts closes response'` passed in Task 1 worker run.
- Android `OkHttpTransportTest`: passed in Task 1 worker run.
- Android retained body focused: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.ByteArraySemanticsTest' --rerun-tasks` passed.
- Android source audit focused: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.SourceContractAuditTest' --rerun-tasks` passed.
- Android app auth parity focused: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.refresh failure clear does not remove newer token committed while cleanup is pending' --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.overlapping refresh failure clear does not recapture newer token generation' --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.refresh load waiting behind skipped failure clear can commit newer session refresh' --rerun-tasks` passed.
- Android auth failure gate focused: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.refresh failure gate does not clear login after loader observed old generation' --rerun-tasks` passed.
- Android manual refresh cleanup focused: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.refresh token if needed unwraps auth refresh failures' --tests 'com.mavio.network.NetworkPipelineTest.refresh token if needed reports non network refresh flight failures' --tests 'com.mavio.network.NetworkPipelineTest.refresh token if needed reports plain auth failures' --rerun-tasks` passed.
- Android broad network: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --rerun-tasks` passed. A concurrent broad run previously hit transient Kotlin/JAR classpath read failures; the serial rerun passed.
- Android broad app-networking: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --rerun-tasks` passed.
- Android CI config validator: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" bash Scripts/validate-network-ci-config.sh` passed.
- iOS auth cleanup focused: `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshFailureClearDoesNotRemoveNewerTokenCommittedWhileCleanupIsPending -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshLoadWaitingBehindSkippedFailureClearCanCommitNewerSessionRefresh -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorOverlappingRefreshFailureClearReportsAnySuccessfulClearToWaiters -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorKeepsRefreshLoadBlockedUntilAllRefreshFailureCleanupsFinish -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorDelaysRefreshLoadWhileRefreshFailureCleanupIsPending -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshFailureCanClearSessionAndReturnToLogin -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshFailureGateDoesNotClearLoginAfterLoaderObservedOldGeneration CODE_SIGNING_ALLOWED=NO` passed.
- iOS manual refresh cleanup focused: `swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/testRefreshTokenIfNeeded'` passed, including plain auth failure cleanup and wrapped cancellation mapping.
- iOS app manual refresh cleanup focused: `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testFactoryProducedClientRefreshFailureThrowsAfterCallingRefreshFailureHandler CODE_SIGNING_ALLOWED=NO` passed.
- iOS package: `swift test --package-path Packages/MavioNetwork` passed, 462 tests.
- iOS app wiring: `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO` passed.
- iOS CI config validator: `ruby Scripts/validate-network-ci-config.rb` passed with `network CI configuration ok`.
- `git diff --check` passed in iOS repo, Android parent repo, and Android `mavio-network` nested repo.
- Final read-only subagent review completed with no unresolved P0/P1/P2/P3 after the manual refresh classification follow-up.
- Follow-up multi-agent review on 2026-07-06 found and this batch fixed: real-backend command/device/path redaction gaps, iOS borrowed auth-session over-close, iOS upload snapshot mid-copy cancellation parity, Android manual refresh fatal-error ordering, auth-401 shared fixture body/reporting coverage, Android Java ABI hiding for internal raw-byte/gate hooks, deterministic iOS cleanup-wait testing, and stale plan/docs metadata.
- Additional verification after those fixes passed:
  - `ruby Scripts/validate-network-ci-config.rb && bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh`
  - `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientCloseLeavesBorrowedLifecycleAwareAuthSessionOpen|NetworkPipelineTests/testNetworkClientCloseClosesOwnedLifecycleAwareAuthSessionOnce|NetworkPipelineTests/testReplaySafeUploadFileSnapshotCopyIsCancellationCooperative|Auth401ReplayContractFixtureTests|ContractFixtureLoaderTests/testReadsAllSharedNetworkContractFixtures'`
  - `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorCancelledRefreshLoadStopsWaitingForPendingCleanup -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorCloseClearsLoadedRefreshAndOwnedResourcesOnce CODE_SIGNING_ALLOWED=NO`
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.refresh token if needed fatal refresh flight error escapes without reporting failure' --tests 'com.mavio.network.Auth401ReplayContractFixtureTest' --tests 'com.mavio.network.ContractFixtureLoaderTest.reads shared contract fixture documents' --tests 'com.mavio.network.SourceContractAuditTest' --tests 'com.mavio.network.OkHttpTransportTest.canceling before queued response body collection starts closes response' --rerun-tasks`
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest' --tests 'com.mavio.app.networking.MavioAPIClientTest.*session owner*' --rerun-tasks`

## Blocked by

None.
