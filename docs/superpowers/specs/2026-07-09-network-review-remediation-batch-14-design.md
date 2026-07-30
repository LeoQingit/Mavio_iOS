# Network Review Remediation Batch 14 Design

## Scope

This batch fixes review findings from the latest multi-agent pass across iOS and Android network runtime, CI trust, ABI containment, and fixture parity. It explicitly does not address deferred URL/host/path/baseURL input-defense work.

## Decisions

- Keep the existing terminal-refresh cancellation-winning policy as an intentional behavior. Tests/docs may clarify it, but runtime behavior will not be changed in this batch.
- Treat CODEOWNERS as GitHub treats it: last matching rule wins. Remote-main verification must not accept a required trusted line if a later untrusted rule overrides it.
- Hide Android internal/test-only Kotlin hooks from Java through `private` constructors/factories or `@JvmSynthetic`, backed by reflection tests.
- For fixture parity, assert both platform-local values and cross-platform equality where the fixture declares equal budgets.
- For Android debug profile safety, make debug-only client construction Kotlin-internal and fail closed for artifact-producing Gradle tasks.
- For iOS close-window behavior, lock the current semantic with tests: durable login-required may change even when an external close-time invalidation handler signal is suppressed.

## Testing Strategy

- Branch-protection verifier probes cover missing remote CODEOWNERS and later untrusted override cases.
- Android ABI tests use reflection to detect Java-visible constructors/methods.
- Fixture loader/runtime tests assert exact case counts and cross-platform timeout budget equality.
- Android network/app checks remain the release gate for implementation changes.
- iOS targeted XCTest/SwiftPM tests are used where possible; full local iOS validator may remain blocked by the current intentionally dirty worktree.
