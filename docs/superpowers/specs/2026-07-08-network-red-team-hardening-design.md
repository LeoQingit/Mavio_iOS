# Network Red-Team Hardening Design

## Context

The July 8 red-team review found no P0 issues, but did find CI false-green paths, Android auth lifecycle edge cases, and parity/test-trust gaps. This batch addresses those findings without changing URL, host, path, or baseURL input-defense behavior.

Gemini memory-backed upload hard caps are explicitly out of scope. The current accepted product decision is to keep ByteArray/Data overloads documented as memory-backed small-payload APIs, with file-backed overloads preferred for large uploads.

## Decisions

### Auth invalidation target

Terminal auth invalidation must move both apps into a login-required app state. iOS already posts a login-required notification and drives `ContentView` state from it. Android must gain the same observable app-level semantic instead of remaining a no-op. Existing wiring issues must distinguish between data-layer invalidation and app-state behavior.

### CI trust model

Required CI jobs must not be skippable by workflow edits that GitHub reports as success. Validators must fail closed on:

- Job-level `if` on required jobs.
- Workflow or job `BASH_ENV` injection.
- Local composite actions in protected Android network CI workflows.
- Gradle dependency verification metadata where XML comments spoof policy.
- Required dependency components that have no artifact-level SHA-256.

### Runtime auth semantics

Android close/drain behavior must be explicit:

- `close()` must not leak uncaught background coroutine exceptions.
- `closeAndDrain()` must surface commit/discard failures according to a documented rule.
- Proactive refresh failure without fallback token must preserve the original refresh failure and match iOS notification semantics.

### Test trust

Coverage and contract tests must prove the expected thing actually ran or compared the external canonical source. Minimum-count smoke tests are insufficient for fixtures that define cross-platform contracts.

## Phases

1. iOS CI false-green hardening.
2. Android CI and Gradle validator hardening.
3. Android auth lifecycle and proactive-refresh parity.
4. Cross-platform auth invalidation app-state parity.
5. Test-trust hardening for coverage, fixtures, and wiring behavior.

## Verification

Each phase must follow TDD: add a failing test or fixture first, run it to observe failure, implement the minimal fix, then run targeted tests. Final verification must include the relevant validators and targeted unit tests for both platforms touched by the phase.
