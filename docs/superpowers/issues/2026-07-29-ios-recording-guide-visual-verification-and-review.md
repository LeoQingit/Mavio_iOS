# Verify and review the Lanhu recording-guide refactor

Status: complete
Labels: ios, recording, ui, test-automation
Priority: P1
Phase: 4 — verification and review
Depends on: `docs/superpowers/issues/2026-07-29-ios-recording-guide-view-refactor.md`
Source: Lanhu project `08b10451-dcea-49e4-8a02-60fec2c17ffc`

## Goal

Prove the completed refactor matches the frozen contract, preserves behavior,
and introduces no unresolved standards or specification findings.

## Verification

- Run focused recording flow, store, layout, and hosted SwiftUI tests.
- Refresh any structured test inventory required by the canonical scripts.
- Run the canonical app unit test script.
- Run an iOS Simulator build and the relevant UI smoke path when available.
- Capture reference-size screenshots for all three pages and compare positions,
  dimensions, colors, and responsive behavior against Lanhu.
- Run independent Standards and Spec reviews through separate subagents.
- Fix accepted findings and repeat affected verification.

## Acceptance criteria

- [x] Reference-size screenshots match the approved 812×375 contract.
- [x] Narrow-screen and wide-screen layout rules are verified.
- [x] Home and Profile journeys preserve all confirmed existing behavior.
- [x] Focused and canonical test/build gates pass, or any unrelated baseline
      failure is reproduced and documented with evidence.
- [x] `git diff --check` passes.
- [x] Independent Standards and Spec reviews have no unresolved findings.
- [x] Earlier tickets contain implementation and verification records and are
      marked complete.

## Review focus

Pixel geometry, exact colors, responsive formulas, existing behavior, test
quality, accessibility, asset provenance, and accidental Camera changes.

## Verification record

### Focused behavior and rendering

The final post-review focused run used the `Mavio Option C TDD` iOS 26.5
Simulator and selected:

- `RecordingGuideLayoutTests`
- `RecordingFlowTests`
- `RecordingGuideStoreTests`
- `RecordingProjectConfigurationTests`
- `MavioUITests/testRecordingGuidePagesLoadInHostingController`
- the restored Profile completion integration coverage

Result: 57 tests executed, 0 failures. These tests cover the three-page order,
Home/Profile completion destinations, exact true/false persistence, Close
discard behavior, the hosted SwiftUI pages, reference/compact/wide geometry,
the no-upscale rule, exact colors, and the 812/667 bottom-control constraints.

### Structured discovery and canonical unit gate

The repository-documented structured discovery was rerun after all remediation.
Xcode discovery was serialized on clean Simulator
`53A7EADB-933B-439D-94E5-E2B24A3905CF` to prevent either test target from
returning an unexpanded placeholder:

```text
MavioTests=1397
MavioInteractionUITests=11
xcodeDisabledTests=0
MavioNetworkTests=674
MavioTennisAnalysis=29
MavioBackendSmokeTests=27
canonicalDeterministicCount=2127
```

Evidence:

- Xcode: `/tmp/mavio-phase4-inventory-xcode-serial-20260729-1816`
- SwiftPM: `/tmp/mavio-phase4-inventory-20260729-1814`

`docs/app-automation-test-inventory.json` and
`docs/app-automation-test-plan.md` were refreshed to fingerprint
`83c14d900312a8e209ed86a41cf8b0449167213eb1040fc59d5d19cd09a1d606`.
The `MavioNetworkTests` increase from 673 to 674 is unrelated baseline drift
found by the required refresh.

`Scripts/run-app-unit-tests.sh` passed from:

`/tmp/mavio-phase4-canonical-unit-final-20260729-1817`

```text
MavioTests:           1397 discovered/executed, 1392 passed, 5 allowed skips
MavioNetwork:          674 discovered/executed/passed
MavioTennisAnalysis:    29 discovered/executed/passed
MavioBackendSmoke:      27 discovered/executed/passed
Failures:                0
Preflight/postflight inventory validation: PASS
```

### Build and canonical UI smoke

The final iOS Simulator build passed. Result bundle:

`/tmp/mavio-phase4-build-final.xcresult`

Canonical UI smoke evidence:

`/tmp/mavio-phase4-ui-smoke-final-20260729-1820`

The canonical runner discovered and executed all 11
`MavioInteractionUITests`: 10 passed and the unrelated existing
`AuthenticationSmokeTests.testFixedLocalAccountLogsInAndReachesHome` failed at
`AuthenticationSmokeTests.swift:132`. Login, Home, relaunch, and Profile all
succeeded; after tapping Logout, `mavio.auth.landing.screen` did not appear
within 10 seconds. A single-test retry on a newly created disposable Simulator
reproduced the same failure:

`/tmp/mavio-phase4-auth-retry-20260729-1827/AuthenticationSmokeRetry.xcresult`

The retry Simulator was shut down and deleted. No recording-guide source is on
the failing path, so this is recorded as a reproducible unrelated baseline
failure rather than a green UI-smoke gate.

### Screenshot evidence and visual comparison

Point-space screenshots are in:

`/tmp/mavio-phase4-guide-screenshots-20260729-1825/reference`

- `guide-mountItHigh-812x375.png` — PASS: two 320×148 cards, 16 gap,
  centered group, 40×40 badge centers on the card bottoms, fixed chrome, and
  disabled Back plus active Next.
- `guide-fillTheFrame-812x375.png` — PASS after stable recapture: three
  208×148 cards at x=78/302/526 with 16 gaps, badge centers on the card
  bottoms, and both Back and Next present.
- `guide-betterResults-812x375.png` — PASS: three 208×148 cards, each
  icon/label group centered; 86×48 Back and 260×48 Done group centered;
  122×20 Skip group trails the physical edge by 24.
- `guide-mountItHigh-667x375.png` — PASS: card/badge artwork scales by
  `(667 - 172) / 640`, while 78 margins, 16 gap, chrome, and buttons remain
  fixed.
- `guide-fillTheFrame-667x375.png` — PASS: cards/badges scale by
  `(667 - 188) / 624`; 78 margins and both 16 gaps remain fixed; Back/Next
  remain centered and unscaled.
- `guide-betterResults-667x375.png` — PASS: the same card scale applies;
  Done contracts to 241 points, retaining the minimum 16-point gap to the
  fixed 122×20 trailing Skip group.

Across all six images, Close stays 24 points from the physical left edge,
the three-segment indicator stays 24 points from the physical right edge and
center-aligned with Close, the cards remain centered at
`screenHeight / 2 - 2.5`, and the rendered palette matches the tested contract:
`#0C0C10`, `#CBFF3D`, `#727285`, and 3% white card fills. The deterministic
layout suite separately verifies widths above 812 do not upscale.

### Independent review

- Standards review: PASS after remediation, no remaining findings.
- Specification review: PASS after remediation, no remaining findings.
- `ruby --disable=gems Scripts/validate-app-automation-plan.rb ...`: PASS.
- `git diff --check`: PASS.
