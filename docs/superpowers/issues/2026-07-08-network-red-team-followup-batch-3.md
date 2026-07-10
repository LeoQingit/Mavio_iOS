Status: ready-for-human
Labels: bug, hardening, network, parity, tdd

# Network Red-Team Follow-Up Batch 3

## What to build

Fix the current P1/P2 findings from the 2026-07-08 multi-agent review without touching deferred URL/host/path/baseURL input-defense work.

## Acceptance criteria

- [x] iOS refresh-failure cleanup handles overlapping public no-gate failures after a newer token generation.
- [x] Android app refresh-failure cleanup matches the iOS overlapping public no-gate semantics.
- [x] iOS Gemini file-backed direct upload no longer snapshots/replays `upload, finalize` and matches Android retry semantics.
- [x] iOS CI validator rejects unreviewed `uses` steps and checkout shadowing.
- [x] Android CI validator rejects ci-config checkout/action/run-step injection and covers Android CODEOWNERS trust roots.
- [x] Repository trust files are protected in-source with CODEOWNERS or an equivalent visible guardrail; remaining GitHub settings are documented as human-required.
- [x] Android auth close drain treats wrapped cancellation as cancellation, not a close failure.
- [x] Upload terminal progress is guarded against cancellation after decode on both platforms.
- [x] Required-test and source-audit gates are hardened enough that they are not only name-presence checks for the current critical paths.
- [x] Focused tests pass for changed areas.

## Blocked by

None for local code. GitHub branch-protection enforcement remains a human repository setting after code changes land.

## Residual follow-up

- Remote GitHub rulesets must require CODEOWNERS review and include `android-network-ci-configuration` as a required Android check.
- `AppNetworkingGradleSmokeTest` still uses source-shape checks for the `requiredAppNetworkingTests` Gradle task. A future TestKit fixture should mutate a temporary required test name and assert the task fails with `Missing required app-networking test execution(s)`.
