# Network Red-Team Follow-Up Design

## Scope

Close the July 8 follow-up findings from the latest multi-agent review. URL, host, path, and baseURL input-defense issues remain out of scope.

## Design

1. Android app auth invalidation must capture the generation cleared by terminal refresh failure atomically. A later session write must not be marked login-required by an older failure path.
2. Android pending refresh-failure clear completion must be fail-closed for waiters. Once the pending clear is detached, every downstream cancellation or exception must still complete the pending result.
3. iOS app auth invalidation must only suppress later login-required attempts after a generation-qualified mark succeeds. A failed mark for an older generation must not block a newer cleared generation from being marked.
4. CI validators must reject false-green workflow shapes discovered by red-team review: job-level `continue-on-error`, runner env/path poisoning, unpinned Android repo env overrides, run steps inserted between validation and test execution, hidden Gradle invocations, and dirty Gradle property gaps.
5. Test trust hardening should prove tests executed in the current run and fix narrow validator/runtime regressions without adding public network API.

## Testing

Every runtime change is covered by a failing test first, then a minimal implementation. CI validator changes use self-probes or shell fixture tests that fail before the validator is tightened. Final verification runs targeted iOS/Android tests, validator tests, and `git diff --check` in both repositories.

## Non-Goals

- No new public network API.
- No broad UI or navigation framework.
- No Android GitHub branch protection or repository settings changes.
- No URL, host, path, or baseURL input-defense changes.
