# Network Test System Hardening Design

> Historical test-system plan. CI and coverage gate state has advanced since this was written; use completed gate/coverage issues, `.github/workflows/`, and `Scripts/*.sh` as current truth.

## Context

The iOS and Android network stacks now have broad unit, app-wiring, and opt-in real-backend coverage. The latest cross-platform real-backend run passed all phases against `http://testing.api.mavio.ai:9000`: preflight, iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation.

The remaining weakness is not raw test volume. It is the engineering loop around the tests:

- There is no repository CI workflow.
- Coverage is not collected as a normal artifact.
- iOS and Android do not consume shared golden fixtures for cross-platform network contracts.
- Several high-risk behavior gaps identified by review are tracked only in prose, not in independently executable issue slices.

This design hardens the test system in two phases. Phase P0 builds the test execution and reporting loop. Phase P1 uses that loop to close concrete network risk gaps with TDD.

## Goals

1. Provide one local command surface and matching GitHub Actions workflows for repeatable network test execution.
2. Collect iOS and Android coverage reports as artifacts without enforcing thresholds in the first version.
3. Add shared golden fixtures for the first cross-platform contract domains: SSRF/URL safety, header policy, and redirect policy.
4. Split the later risk-remediation work into independently implementable issues.
5. Preserve the opt-in safety boundary for destructive real-backend tests.

## Non-Goals

- Do not make real-backend tests run automatically on every pull request.
- Do not introduce coverage failure thresholds in the first version.
- Do not implement every risk gap in P0.
- Do not rewrite existing test suites or replace XCTest/JUnit.
- Do not touch unrelated generated documentation files currently untracked in the iOS workspace.

## Decisions

### Execution Strategy

Use a dual-track execution model:

- Local scripts are the canonical commands for humans, Codex agents, and CI.
- GitHub Actions calls those scripts instead of duplicating command logic inline.

This prevents local and CI behavior from drifting.

### CI Workflows

Add two workflow families:

1. Pull-request/unit workflow:
   - iOS package tests.
   - iOS app network wiring tests.
   - Android JVM tests for `:mavio-network:test` and `:mavio-app-networking:test`.
   - Coverage report generation.

2. Manual real-backend workflow:
   - Triggered only by `workflow_dispatch`.
   - Uses repository secrets or manual inputs for base URL and credentials.
   - Runs the existing synchronized cross-platform real-backend runner.
   - Uploads logs as artifacts.

The real-backend workflow is intentionally not a PR gate.

### Coverage

First implementation collects reports only:

- iOS: enable or invoke coverage collection for relevant XCTest runs and export `xccov` output.
- Android: add Kover or an equivalent Kotlin-friendly coverage tool and export HTML/XML reports.

No threshold or baseline check is enforced in P0. A later follow-up can record the baseline and fail only on coverage regression.

### Golden Fixtures

Add language-neutral fixture files for:

- SSRF and URL host safety.
- Header policy behavior.
- Redirect policy behavior.

Both iOS and Android tests must read the same fixture data. The first driver implementation should be intentionally small: enough to prove the shared-fixture path works and to cover the highest-value examples in each domain.

Decoder/error mapping fixtures are deferred. That domain has more model-specific details and should be designed after the first three fixture drivers establish the pattern.

### Risk Gap Follow-Up

The risk-remediation phase is split into issues instead of bundled into the CI/fixture task. Candidate slices include:

- iOS redirect method gate for non-idempotent requests and uploads.
- iOS upload URL port policy.
- iOS SSRF 6to4 anycast parity.
- App token nil-expiry semantics.
- Transport retry idempotency parity.
- Close/teardown stress tests.
- Removal of real-time waits in brittle tests.

Each risk issue must use TDD: write the failing behavior test first, implement the minimal behavior change or test-only guard, then verify and review.

## Architecture

### Local Script Layer

Create small scripts under the iOS repository `Scripts/` because the existing synchronized real-backend runner already lives there and knows how to coordinate the Android repository. Scripts should accept environment overrides for the Android repo path, Java home, Android SDK, and simulator/device choices.

Expected local entry points:

- Unit test runner.
- Coverage report runner.
- Real-backend runner wrapper or documented use of the existing script.

Scripts should print exact commands and artifact locations.

### GitHub Actions Layer

Workflows should call the local scripts. They should upload:

- iOS test results or coverage summaries.
- Android Kover reports.
- Real-backend logs for manual runs.

Secrets must not be echoed. Real-backend account data must be passed through environment variables only.

### Fixture Layer

Fixtures should live in a shared, stable location reachable from both repositories. The implementation plan must choose one of these layouts:

- Store fixtures in the iOS repo and configure Android tests to read them by environment/path.
- Store fixtures in a shared directory under the parent `Mavio` workspace and provide path overrides.
- Duplicate fixtures into both repos only if CI pathing makes a shared file impractical, with a checksum guard to detect drift.

The preferred design is a single shared fixture source plus path overrides.

Fixture records should include a human-readable case id, input fields, expected result, and a short reason. Tests should report the case id on failure.

## Safety and Cleanup

Real-backend tests remain destructive but opt-in. The manual workflow must require explicit trigger and secrets. Logs may include disposable account emails and should be treated as test artifacts, not public docs.

Existing cleanup identity checks must remain in place. New tests must not delete an account unless the disposable identity has already been verified.

## Testing Strategy

P0 testing verifies the test system itself:

- Local unit script returns success when current unit suites pass.
- Coverage script emits expected artifact files.
- Fixture drivers fail on an intentionally wrong local fixture during red verification, then pass with correct data.
- Manual real-backend workflow command path is exercised locally through the existing runner before claiming readiness.

P1 testing is per risk issue:

- One failing test per behavior.
- Minimal implementation or test fixture update.
- Targeted verification.
- Relevant full suite or cross-platform fixture driver verification.

## Issue Slices

The implementation should be split with `to-issues` after the plan is written. Proposed slices:

1. Local and CI unit-test command surface.
2. Coverage artifact collection.
3. Manual real-backend workflow.
4. Shared golden fixture schema and SSRF driver.
5. Header policy fixture driver.
6. Redirect policy fixture driver.
7. Risk-remediation issues for the concrete P1 gaps.

The first six slices are infrastructure or contract-test work. The seventh becomes multiple TDD issues.

## Open Constraints

- The implementation must respect the Android submodule boundary. Changes inside `mavio_android/mavio-network` require a submodule commit and a parent pointer commit.
- The iOS workspace currently contains unrelated untracked documentation files. They are out of scope.
- CI cannot assume a hosted macOS runner has Android emulator acceleration suitable for instrumentation. The PR workflow should start with JVM/unit coverage; device real-backend execution belongs to the manual workflow.

## Success Criteria

- A developer can run the unit test gate locally with one documented command.
- CI can run the same unit gate through GitHub Actions.
- Coverage reports are uploaded or written to predictable artifact locations.
- Manual real-backend workflow is opt-in and uses the existing synchronized runner.
- iOS and Android consume the same first-batch golden fixtures for SSRF, header policy, and redirect policy.
- P1 risk work is represented as concrete issue files ready for TDD implementation.
