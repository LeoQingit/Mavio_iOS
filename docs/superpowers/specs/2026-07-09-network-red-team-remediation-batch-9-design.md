# Network Red-Team Remediation Batch 9 Design

## Scope

This batch fixes accepted findings from the latest multi-agent review. It intentionally excludes URL/host/path/baseURL input-defense work and Gemini memory-backed hard caps.

## Decisions

1. iOS CI trust must fail closed on non-enforcing GitHub rulesets. A ruleset in `evaluate` mode is not protection and must not satisfy branch-protection verification.
2. CI trust roots include every source-controlled input that can change what network tests execute: workflow files, scripts, Xcode project/scheme wiring, CODEOWNERS, `.gitmodules`, and the MavioNetwork package pin.
3. Auth invalidation must be tested through the production refresh-client adapter, not only through direct coordinator calls.
4. Login-required is an app-visible terminal state. Production session clearing for logout/invalidation must not leave a stale normal shell with no token. Test reset helpers may still clear state without requiring login.
5. Android auth reads must not prefer an older token once `loginRequired` is true.
6. Upload progress observers are diagnostics/UI notifications. Non-cancellation exceptions from initial `0.0` progress are best-effort and must not abort the upload.
7. Terminal refresh authentication failures should fail/report immediately, not consume all refresh retry attempts. The accepted fallback policy for unknown refresh errors with an old token remains unchanged.

## Verification

Use behavior tests where possible. Source-shape tests may remain as additional guardrails but cannot be the only proof for production auth wiring or branch-protection verifier behavior.
