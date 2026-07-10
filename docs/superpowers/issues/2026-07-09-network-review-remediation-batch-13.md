Status: ready-for-agent

## What to build

Fix the latest multi-agent network review findings without changing the settled URL/baseURL/host/path input-defense deferral and without adding a Gemini memory-backed upload hard cap.

This batch hardens Android missing-token auth semantics, CI trust gates, Android required-test truthfulness, JVM test-hook ABI exposure, and debug-profile release safety.

## Acceptance criteria

- [ ] Android protected no-token app-auth paths match iOS cancellation-winning behavior before login-required reporting.
- [ ] Android protected no-token app-auth paths preserve the primary auth error when invalidation callbacks throw.
- [ ] Branch-protection verification fails closed when required checks are not configured to require up-to-date branches.
- [ ] CODEOWNERS trust roots cover the network/app-auth source files that CI validators already treat as gate truth.
- [ ] iOS network unit/coverage workflow validation prevents fixture tests from being redirected to non-canonical fixtures.
- [ ] Android required-test smoke tests prove display names are inside the required Gradle maps, not merely somewhere in the build script.
- [ ] Android app-networking OkHttp source audit rejects direct fully-qualified `okhttp3.*` references.
- [ ] Android core test/debug hooks are hidden from Java callers, with an ABI regression test.
- [ ] Android debug app network profile remains available for local development but is forbidden in release/publish/CI gates.

## Blocked by

None - can start immediately.
