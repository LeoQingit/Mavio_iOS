# Network P1 Gate And Parity Remediation Design

Date: 2026-07-07
Status: Approved for implementation

## Scope

This design covers the three P1 findings confirmed by the latest multi-agent review:

- iOS app coverage can pass while critical app networking/request files have no coverage.
- Gradle strict dependency-verification validators can accept strict text that is not part of the executed `./gradlew` invocation.
- Closed auth-session access reports different runtime error semantics on iOS and Android.

URL, host, path, and baseURL input-defense work remains out of scope. Android GitHub remote protection remains out of scope for this pass.

## Decisions

### iOS Critical App Coverage

The app coverage gate must keep the existing target aggregate threshold and add a critical file/area threshold. The gate must fail closed when a required critical file pattern is absent from the `xccov` JSON, when matched files have zero executable lines, or when their line coverage is below the configured minimum.

The first critical set is app network wiring and request code:

- `Mavio/Networking/`
- `Mavio/Requests/`

The minimum defaults to the app aggregate minimum unless overridden by `MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT`.

### Gradle Strict Invocation Validation

Validators must evaluate actual executable `./gradlew` invocations. `--dependency-verification strict`, `--no-daemon`, and the required network tasks must be present before the first shell command separator in the same `./gradlew` command.

Text in comments, heredocs, `echo`, or later shell commands must not satisfy the gate.

### Auth Session Close Semantics

Closed auth-session access should be cancellation on both platforms. Closing an auth session is lifecycle cancellation, not a malformed endpoint or caller input error.

iOS will change `CoordinatedAuthSessionCloseState.ensureOpen()` to throw `CancellationError` after close. Android already throws `CancellationException`; its behavior remains unchanged but receives parity coverage where useful.

## Verification

Each slice uses TDD:

- Add a failing validator or behavior test first.
- Implement the narrowest change.
- Run focused tests and relevant validators.
- Use read-only subagent review for final parity and gate robustness.
