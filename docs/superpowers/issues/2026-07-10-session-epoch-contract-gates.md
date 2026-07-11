# Lock Session Epoch Semantics In Shared Contract Gates

Status: complete
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 6

## What to build

Publish one byte-identical shared session-epoch fixture and make both platforms consume every required decision case. Register the runtime tests in existing required-test, checksum, mirror, and coverage gates so the behavior cannot silently disappear or drift.

## Acceptance criteria

- [x] Shared cases cover retry, 401 replay, proactive fallback, same-epoch refresh, cancellation, stale delivery, transitions, lease cleanup, sign-out races, stale gates, and refresh lifecycle cleanup.
- [x] Fixture consumers use fixed scenario enums rather than a generic event interpreter.
- [x] Canonical and Android fixture copies and checksum manifests match byte-for-byte.
- [x] Existing iOS and Android required-test/coverage gates include the epoch behavior tests.
- [x] Full unit, check, mirror, and iOS TSan commands pass without skipped epoch tests.

## Verification

- iOS package: 550 tests passed normally and under Thread Sanitizer.
- iOS app network wiring: 159 tests passed through the required-test runner.
- Android: `:mavio-network:check` and `:mavio-app-networking:check` passed with required-test and JaCoCo verification tasks executed.
- Cross-platform wrapper passed while its incoming `JAVA_HOME` pointed at JDK 21, proving the runner selected an exact JDK 17 runtime.
- Canonical and Android fixture manifests and all 14 fixture files match under strict mirror validation.
- Independent review removed unbound numeric observation fields from `session-epoch.json`; the fixture now honestly enforces the 20-scenario registry and dual-platform required-test mapping, while the executed runtime tests own concrete count/state assertions.
- PATH fallback now revalidates the resolved `java.home` with its own `bin/java`; a Java 17 shim that resolves to JDK 21 is rejected by both unit and coverage runners.
- The aggregate coverage collector still exits 1 because the pre-existing `AppNetworkEnvironmentProvider.swift` file gate counts unreachable hard-coded baseURL `preconditionFailure` branches (76% versus 80%). Epoch package coverage and both Android coverage gates pass; changing URL/baseURL defense or lowering its threshold is intentionally outside this task's accepted scope.

## Blocked by

- `2026-07-10-retired-session-sign-out.md`
