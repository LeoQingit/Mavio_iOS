# Reconcile the whole-App automation plan and test inventory

Status: complete
Labels: test-automation, ios, docs, inventory
Priority: P0
Phase: P0
Parent: `docs/app-automation-test-plan.md`
Depends on: None

## Goal

Make the plan describe the current repository before changing any test gate.

## Scope

- Correct the obsolete claim that the project has no UI-testing target.
- Record the existing `MavioInteractionUITests` target, shared scheme, and real
  `XCUIApplication` interaction tests.
- Inventory `MavioTests`, `MavioNetwork`, `MavioTennisAnalysis`,
  `MavioBackendSmoke`, and `MavioInteractionUITests` with their current CI boundary.
- Record counts only when produced by a reproducible discovery command.

## TDD slices

1. Add a repository-consistency check that fails while the plan claims the existing
   UI target is absent.
2. Correct the plan and inventory until the check passes.

## Verification

- Inspect `Mavio.xcodeproj/project.pbxproj` and the shared scheme.
- Run structured test discovery for each target/package being counted.
- Run the repository-consistency check and `git diff --check`.

## Acceptance criteria

- The plan reuses, rather than duplicates, `MavioInteractionUITests`.
- The inventory distinguishes unit, UI, real-backend, and physical-device coverage.
- Current CI omissions are explicit and evidence-backed.

## Review focus

Compare every inventory claim with the project, scheme, test directories, and workflows.

## Implementation result

- Added `Scripts/validate-app-automation-plan.rb` as the public repository-consistency
  CLI seam. It derives the UI-target fact from the project, shared scheme, and real
  `XCUIApplication` source before checking the plan.
- Recorded the expected RED before editing the plan: the plan omitted
  `MavioInteractionUITests` and `Mavio.xcscheme`, and proposed the duplicate
  `MavioAppUITests` target.
- Reconciled `docs/app-automation-test-plan.md` to reuse the existing target and
  added a structured inventory for all five requested test collections.
- Distinguished unit, black-box UI, real-backend, and physical-device coverage, and
  documented the current CI omissions without changing project, scheme, product, or
  workflow files.

## Verification result

Commands run:

```bash
ruby Scripts/validate-app-automation-plan.rb
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=6B868684-350A-4714-A9BA-B0528C4D0025' \
  -enumerate-tests -test-enumeration-style flat \
  -test-enumeration-format json \
  -test-enumeration-output-path /tmp/mavio-app-test-inventory.json \
  CODE_SIGNING_ALLOWED=NO
swift test --package-path Packages/MavioNetwork list
swift test --package-path Packages/MavioTennisAnalysis list
swift test --package-path Tools/MavioBackendSmoke list
git diff --check
```

Observed structured discovery: `MavioTests=1337`,
`MavioInteractionUITests=8`, `MavioNetworkTests=673`,
`MavioTennisAnalysis=29`, and `MavioBackendSmokeTests=27`; Xcode reported zero
disabled tests. The final consistency check is GREEN. Independent review remains
required before closing this ticket.

## Independent-review remediation

The first independent review found that the initial CLI could fail open when one of
the repository facts disappeared and that the documented fixed enumeration output
path was not repeatable. The remediation stayed within this ticket and followed
three additional RED/GREEN slices through the public CLI:

1. RED: a fixture with `MavioInteractionUITests` only in `BuildAction`, not
   `TestAction`, was accepted. GREEN: `--root` fixture injection was added and the
   project PBXNativeTarget, scheme TestAction, and source facts now fail independently.
2. RED: a Swift comment mentioning `XCUIApplication()` was accepted. GREEN: comments
   are removed before requiring both a real `XCUIApplication()` call and a `test...`
   method.
3. RED: a plan row with UI count 7 passed against structured count 8. GREEN: the
   validator now requires exactly one positive row for each collection and compares
   every plan count with `docs/app-automation-test-inventory.json`.

The evidence file explicitly records snapshot date `2026-07-23`, toolchain
`Xcode 26.6 (17F113)`, discovery mechanism, collection names, and counts. The plan
states that this is an audited snapshot rather than continuous dynamic discovery.
Its Xcode command now creates a unique `mktemp -d` output directory. Running that
command twice consecutively succeeded both times with:

```text
pass=1 MavioTests=1337 MavioInteractionUITests=8
pass=2 MavioTests=1337 MavioInteractionUITests=8
```

Remediation verification:

```bash
ruby --disable=gems -c Scripts/validate-app-automation-plan.rb
ruby --disable=gems -c Scripts/validate-app-automation-plan-tests.rb
ruby --disable=gems Scripts/validate-app-automation-plan-tests.rb
ruby --disable=gems Scripts/validate-app-automation-plan.rb \
  --evidence docs/app-automation-test-inventory.json
git diff --check
```

Status remains `ready-for-review`; an independent reviewer must decide closure.

### Standards re-review remediation

A standards re-review then identified that matching Markdown and JSON could both be
stale after test discovery inputs changed. A further TDD slice reproduced RED by
changing `MavioTests/AppTests.swift` after fixture evidence generation; the previous
validator still returned success.

GREEN binds evidence to the current repository with a deterministic SHA-256 over
sorted project/scheme, App unit/UI Swift tests, both Package manifests/tests, and the
backend smoke manifest/tests. The validator recomputes `sourceFingerprint`, rejects
drift with a rerun-discovery diagnostic, and requires the structured Xcode evidence
field `xcodeDisabledTests` to equal the observed value 0. The plan documents that the
fingerprint proves discovery inputs are unchanged but does not replace structured
Xcode/SwiftPM discovery.

As a non-behavioral cleanup after GREEN, the fixture probes now share
`run_validator`, `assert_accept`, `assert_reject`, and `with_fixture` helpers instead
of repeating CLI/status handling. Scope remains documentation and its validator;
project, scheme, workflows, production sources, and product tests are unchanged.

### Final standards remediation

The final standards review identified two remaining fingerprint gaps. They were
closed as four narrow RED/GREEN slices:

1. RED: adding an `app-unit.yml` workflow and its repository-local runner did not
   invalidate evidence. GREEN: every ordinary file under `.github/workflows` now
   participates in the fingerprint.
2. RED: after refreshing evidence for that new workflow, changing only its referenced
   runner did not invalidate evidence. GREEN: existing repository-local `Scripts/...`
   references are followed recursively from workflow content; the validator and its
   probes are explicitly excluded to avoid evidence self-binding.
3. RED: adding a non-Swift JSON fixture under `MavioTests` did not invalidate
   evidence. GREEN: all ordinary files below App unit/UI and all three Package test
   directories now participate, rather than only `*.swift`.
4. RED: adding `TestPlans/AppAutomation.xctestplan` outside the Xcode project bundle
   did not invalidate evidence. GREEN: full-repository `**/*.xctestplan` is
   fingerprinted, including the currently empty case and future additions.

The plan now lists the exact fingerprint scope and explicitly limits its claim: it
protects discovery inputs and the documented CI selection boundary, not runtime
execution results, backend availability, or physical-device evidence.

## Final review result

Independent Spec and Standards reviews passed with no unresolved P0-P3 findings.
The validator probes, real-repository validation, Ruby syntax checks, evidence
fingerprint check, and `git diff --check` passed. P0-02 may start.
