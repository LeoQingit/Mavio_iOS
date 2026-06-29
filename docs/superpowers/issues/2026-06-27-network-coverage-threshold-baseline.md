# Network Coverage Threshold Baseline

Status: completed

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

After several CI coverage artifacts exist, establish explicit baseline thresholds for network modules.

Fourth-round review found that CI still collected coverage without enforcing a threshold. This slice promotes the iOS app `NetworkWiringTests` coverage artifact into a release gate while leaving SwiftPM package and Android coverage/report collection unchanged.

## Acceptance criteria

- [x] iOS package/app coverage artifacts are available from CI.
- [ ] Android JVM coverage or test report artifacts are available from CI.
- [x] Baseline is chosen from observed artifacts, not guessed.
- [x] Threshold failures are introduced only after baseline agreement.
- [x] iOS app coverage below the configured minimum fails `Scripts/run-network-coverage.sh`.
- [x] Coverage artifacts are written under the summary log directory instead of a child phase timestamp directory.

## Baseline

- Observed iOS app target coverage from `MavioTests/NetworkWiringTests`: 84.46% (`652/772` lines).
- Initial gate: `MAVIO_IOS_APP_COVERAGE_MIN_PERCENT=80.0`.
- Target: `MAVIO_IOS_APP_COVERAGE_TARGET_NAME=Mavio.app`.
- SwiftPM package coverage continues to be collected only; this avoids mixing SwiftPM `llvm-cov` parsing into the first enforcement slice.
- Android report artifact enforcement remains a separate follow-up because the iOS coverage workflow skips Android in CI and the Android unit job currently uploads only the iOS runner logs.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
Scripts/run-network-coverage.sh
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
