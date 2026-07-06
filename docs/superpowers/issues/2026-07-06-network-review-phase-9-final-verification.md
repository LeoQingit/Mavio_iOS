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

- iOS pin: `.github/network-ci/android-ref.txt` was later refreshed by follow-up work and currently targets Android root `ea16dd2e807c76aeb526c3747b9928fb4709cfda`. This record is historical; the exact current pin file is the source of truth.
- Android reverse pin currently targets iOS `8b6fbecd17d7e14c97f96005c669b0797278a94f`. Pin-only, ledger-only, and docs-only commits are intentionally not chased recursively; later remediation batches perform their own final pin refresh.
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
