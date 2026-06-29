# Network Coverage Threshold Baseline

Status: completed

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

After several CI coverage artifacts exist, establish explicit baseline thresholds for network modules.

Fourth-round review found that CI still collected coverage without enforcing a threshold. This slice promotes the iOS app `NetworkWiringTests` coverage artifact and Android critical network-core Jacoco coverage into release gates.

## Acceptance criteria

- [x] iOS package/app coverage artifacts are available from CI.
- [x] Android JVM coverage and test report artifacts are available from CI.
- [x] Baseline is chosen from observed artifacts, not guessed.
- [x] Threshold failures are introduced only after baseline agreement.
- [x] iOS app coverage below the configured minimum fails `Scripts/run-network-coverage.sh`.
- [x] Coverage artifacts are written under the summary log directory instead of a child phase timestamp directory.

## Baseline

- Observed iOS app target coverage from `MavioTests/NetworkWiringTests`: 84.46% (`652/772` lines).
- Initial gate: `MAVIO_IOS_APP_COVERAGE_MIN_PERCENT=80.0`.
- Target: `MAVIO_IOS_APP_COVERAGE_TARGET_NAME=Mavio.app`.
- SwiftPM package coverage continues to be collected only; this avoids mixing SwiftPM `llvm-cov` parsing into the first enforcement slice.
- Android `mavio-network` critical coverage gate: aggregate Jacoco line covered ratio >= 90% across selected core safety class families in `NetworkDestination.kt`, `EndpointRequestPreparer.kt`, `EndpointReplayRules.kt`, and `TransportRetryPolicy.kt`. This is not a per-class 90% threshold.
- Android unit CI now runs `:mavio-network:check`, so `jacocoTestCoverageVerification` is merge-blocking when the Android JVM job is a required check.
- Android coverage collection now runs `:mavio-network:check :mavio-network:jacocoTestReport :mavio-app-networking:test` and copies the `mavio-network` Jacoco report into coverage artifacts.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
Scripts/run-network-coverage.sh
```

Android focused checks:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-network:jacocoTestCoverageVerification
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-network:check

cd /Users/leoqin/Developer/Mavio/mavio_ios
env -u JAVA_HOME MAVIO_SKIP_IOS=1 MAVIO_TEST_TIMEOUT_SECONDS=600 Scripts/run-network-unit-tests.sh
env -u JAVA_HOME MAVIO_SKIP_IOS=1 MAVIO_TEST_TIMEOUT_SECONDS=600 Scripts/run-network-coverage.sh
```

Focused parser checks:

```bash
tmp_json=$(mktemp)
printf '{"targets":[{"name":"Mavio.app","lineCoverage":0.799,"coveredLines":799,"executableLines":1000}]}' > "$tmp_json"
if Scripts/run-network-coverage.sh __enforce_ios_app_coverage_threshold "$tmp_json" Mavio.app 80; then
  echo "expected low coverage fixture to fail"
  exit 1
fi
printf '{"targets":[{"name":"Mavio.app","lineCoverage":0.8446,"coveredLines":844,"executableLines":999}]}' > "$tmp_json"
Scripts/run-network-coverage.sh __enforce_ios_app_coverage_threshold "$tmp_json" Mavio.app 80
rm -f "$tmp_json"
```
