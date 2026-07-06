Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Run final validators, focused tests, pin refresh, and multi-agent read-only review after the remediation phases complete.

## Acceptance criteria

- [x] iOS and Android validators pass.
- [x] Focused iOS and Android changed-area tests pass.
- [x] Cross-repo pins reflect the latest substantive counterpart commits.
- [x] Four worktrees/subrepos are clean.
- [x] Final multi-agent review reports no unresolved Critical or High findings.

## Blocked by

- All previous remediation phases.

## Completion notes

- iOS pin: `.github/network-ci/android-ref.txt` now targets Android root `ca8af5f3b756cfec8ebcfdb7e1bf9e1f74447588`, the latest July 6 Android root commit with substantive runtime, test, and source-audit remediation.
- Android reverse pin was refreshed to the July 6 iOS pin/docs commit after iOS pin refresh. Pin-only and ledger-only commits are intentionally not chased recursively.
- Verified iOS:
  - `ruby Scripts/validate-network-ci-config.rb`
  - `swift test --filter 'RedirectPolicyContractFixtureTests|NetworkPipelineTests/testDefaultManagedSessionAllowsSameOriginRedirect|NetworkPipelineTests/testDefaultManagedSessionRejectsCrossOriginRedirect|NetworkPipelineTests/testDefaultManagedSessionRejectsSameOriginPostRedirect'`
  - `swift test` in `Packages/MavioNetwork` passed 450 tests.
- Verified Android:
  - `./gradlew --no-daemon --dependency-verification strict test` in `mavio-network`
  - `./gradlew --no-daemon --dependency-verification strict check` in `mavio-network`
  - `./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest' --tests 'com.mavio.app.networking.MavioAPIClientTest'`
  - `bash Scripts/validate-network-ci-config.sh`
  - `bash Scripts/validate-gradle-wrapper.sh`
  - `bash Scripts/validate-gradle-dependency-verification.sh`
  - `bash Scripts/validate-gradle-dependency-verification-tests.sh`
- Final multi-agent review:
  - Android runtime: no findings.
  - Android root/app integration: no findings.
  - iOS/ledger review found stale pins/docs; fixed by the July 6 pin refresh.
