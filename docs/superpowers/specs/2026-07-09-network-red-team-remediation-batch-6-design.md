# Network Red-Team Remediation Batch 6 Design

## Scope

This batch handles source-level remediations from the latest red-team review. It does not change deferred URL/host/path/baseURL input-defense work and does not directly mutate remote GitHub branch-protection settings.

## Approach

The source-owned fixes stay narrow:

- Treat Android `mavio-network` as the parent repository trust-root gitlink. CODEOWNERS and the validator must cover the literal `mavio-network` path because submodule pointer changes are represented as a parent-repo gitlink, not as child file paths.
- Align documentation with verifier truth. `verify-branch-protection.sh` remains the executable source of required check contexts; docs must not suggest a weaker Android setting.
- Add strict local evidence mode rather than removing existing development flexibility. Existing skip/threshold env vars can remain for local debugging, but a release-evidence mode must reject them and fail if either platform is skipped.
- Keep retry policy helper fixtures, but add pipeline-level assertions that prove endpoint execution actually consumes HTTP status retry decisions and attempt budgets.
- Clarify missing-token layering. App adapters own durable login-required invalidation for protected Mavio endpoints. Core network pipeline remains platform-neutral and reports missing bearer tokens as invalid request.

## Testing

Use targeted tests and validators:

- Android validator self-tests for CODEOWNERS gitlink coverage.
- iOS shell/Ruby validators for strict local gate behavior and branch-protection docs.
- Swift/Kotlin retry pipeline tests driven by the existing retry HTTP status fixture or a focused representative case.
- Existing missing-token app tests remain the behavior guard; docs/contract tests should prevent future layer confusion.

## Non-Goals

- Do not auto-change GitHub branch-protection settings.
- Do not redesign auth state machines.
- Do not add global memory caps for Gemini memory-backed uploads.
