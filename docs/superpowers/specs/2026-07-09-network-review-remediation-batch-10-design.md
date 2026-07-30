# Network Review Remediation Batch 10 Design

## Decisions

Fix the four review findings that are narrow, actionable, and consistent with current project policy.

Android custom auth wrappers must preserve every auth-session capability the delegate exposes. The borrowed owner remains a lifecycle wrapper only; it must not downgrade a gate-aware delegate to a gate-less session.

iOS required-test enforcement must use one canonical set of required `NetworkWiringTests` in practice. Because the current scripts embed Ruby literals, this batch will synchronize the literals rather than introduce a shared generator.

Android CI validation must treat root `gradle.lockfile` as a trust-root file and must run standalone Gradle probes with explicit strict dependency verification.

iOS retry docs will stay true by adding the missing behavior test for the composite retry boundary.

## Out Of Scope

Gemini memory-backed upload hard caps remain intentionally deferred.

Cancellation-after-terminal-refresh-failure remains cancellation-winning across both platforms.

URL, host, path, and baseURL input-defense issues remain in the existing deferral backlog.

## Testing

Use TDD for each behavior:
- Android app-networking test for borrowed wrapper gate forwarding.
- iOS script validator/static sync plus targeted app test guard checks.
- Android CI validator tests and `:mavio-network:check` / `:mavio-app-networking:check` as relevant.
- iOS `swift test` targeted to the new retry composite test.

## Self Review

No placeholders. The scope excludes previously accepted risks. The design keeps public API unchanged and only hardens wrappers, tests, and CI guard behavior.
