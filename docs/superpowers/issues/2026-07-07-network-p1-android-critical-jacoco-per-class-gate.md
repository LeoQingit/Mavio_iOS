Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Tighten Android critical coverage enforcement so low coverage in a single critical network/auth/session class cannot be hidden by bundle-level aggregate coverage.

## Acceptance criteria

- [x] The `mavio-network` coverage gate no longer uses bundle aggregation for critical line and branch rules.
- [x] The gate fails when a listed critical class is missing or below the configured threshold.
- [x] The failure identifies the class or exact XML verification target that failed.
- [x] A deterministic smoke test or negative probe proves bundle aggregation cannot silently pass.

## Verification

- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-network:jacocoTestCoverageVerification --rerun-tasks` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.critical coverage gate is enforced per class' --tests 'com.mavio.network.GradleSmokeTest.module build script gates critical network coverage with jacoco'` passed.

## Blocked by

None - can start immediately.
