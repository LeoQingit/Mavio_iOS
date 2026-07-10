Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

Make the Android critical coverage gate fail closed when an expected critical class family has zero compiled/Jacoco matches.

## Acceptance criteria

- [x] A dedicated Gradle task verifies critical coverage target presence.
- [x] `check` depends on the target-presence task and Jacoco coverage verification.
- [x] Failure output lists the missing critical target patterns.
- [x] Smoke tests guard the task wiring.

## Verification

- RED: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.*coverage*'` failed before implementation because `verifyCriticalNetworkCoverageTargets` and `check` wiring were missing.
- GREEN: same smoke-test command passed after adding the task and wiring.
- GREEN: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-network:jacocoTestReport :mavio-network:verifyCriticalNetworkCoverageTargets :mavio-network:jacocoTestCoverageVerification` passed.
- REVIEW: Subagent review found branch-only critical classes were present-checked but not included in Jacoco verifier class directories. Fixed by using a shared line+branch union for both presence and Jacoco verification inputs, then reran both GREEN commands.

## Blocked by

None - can start immediately.
