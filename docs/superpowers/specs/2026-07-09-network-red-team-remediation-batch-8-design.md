# Network Red Team Remediation Batch 8 Design

## Scope

This batch fixes the latest multi-agent review findings without changing URL, host, path, or baseURL input-defense behavior, and without adding a hard cap to Gemini memory-backed uploads.

## Approach

Use the current framework semantics as the source of truth and close test-trust gaps with behavior tests where practical. Keep runtime changes narrow:

- iOS upload progress should consistently expose the accepted initial `0.0` contract, and all existing progress tests must agree with that contract.
- Android CI should verify its own remote branch protection and harden early supply-chain steps with the same shell discipline as later gates.
- Android app auth invalidation should expose a default login-required signal instead of relying only on optional caller wiring.
- Required tests should assert observable behavior or method-local evidence, not broad file-level source tokens.
- Retry and auth failure tests should cover body-preservation and oversized 401 reporting edge cases.

## Non-goals

- No URL/host/path/baseURL validation work.
- No Gemini memory-backed hard cap.
- No broad refactor of the network stack.
- No GitHub remote setting mutation from this local batch.

## Success Criteria

- `swift test --package-path Packages/MavioNetwork` no longer fails due to upload progress contract drift.
- Android CI config validator rejects missing remote branch-protection verification and non-hardened early validator steps.
- Android auth terminal invalidation has a default app-observable login-required transition.
- iOS and Android required-test gates are harder to satisfy with comments or unrelated helper tokens.
- Android retry HTTP status pipeline tests assert POST body and upload payload preservation.
- Android 401 oversized terminal auth failure is reported before response-size failure escapes.
