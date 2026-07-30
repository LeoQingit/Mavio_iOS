# Network Review Remediation Batch 13 Design

## Scope

This batch closes review findings from the latest 8-agent pass. It deliberately excludes URL/host/path/baseURL input-defense work and does not add a Gemini memory-backed upload hard cap.

## Design

### Android missing-token auth semantics

Android app-auth missing-current-token paths should match the existing iOS behavior: after the test hook, cancellation may win before login-required reporting. If reporting does happen, the request should still throw the intended `NetworkError.InvalidRequest`; failures from the app invalidation callback should be attached as suppressed failures instead of replacing the primary auth error.

### CI trust gates

Branch-protection verifiers should require strict/up-to-date checks for both classic branch protection and rulesets. CODEOWNERS trust roots should cover the same source surfaces that dirty-tree guards treat as CI truth. iOS workflow validation should fail closed if unit/coverage jobs introduce `MAVIO_NETWORK_CONTRACT_FIXTURES` or otherwise allow fixture redirection away from the repository canonical fixtures.

### Android required-test and source audits

Gradle smoke tests should parse the relevant `requiredNetworkTests` and `requiredAppNetworkingTests` map blocks, then assert every required display name appears inside the map block. The OkHttp source audit should reject both imports and fully-qualified `okhttp3.*` references in app-facing production sources.

### Android JVM ABI/test hooks

Core testing hooks should remain Kotlin-internal test utilities but must not be Java-callable from production artifacts. Add `@JvmSynthetic` where it hides companion factories from Java source, and add ABI tests that inspect classfile/reflection visibility for the known hook surfaces.

### Debug profile release safety

The debug app network profile remains a local/development option. Release/publish/CI verification should fail if the app networking module is built with `-Pmavio.appNetworkProfile=debug`, and docs should state this clearly.

## Testing

Each slice gets a behavior test or validator probe before implementation:

- Android auth coordinator tests for cancellation-before-report and handler-throws preserving `InvalidRequest`.
- Shell/Ruby validator probes for branch-protection strictness, CODEOWNERS coverage, and fixture env rejection.
- Android Gradle smoke tests for required map membership and FQCN OkHttp audit.
- Android ABI tests for Java-hidden core hooks.
- Gradle/profile tests for release/CI debug-profile rejection.
