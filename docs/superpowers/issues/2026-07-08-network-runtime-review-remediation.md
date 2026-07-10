Status: complete

# Network Runtime Review Remediation

## What to build

Resolve the latest runtime-review findings while preserving the accepted auth decision: iOS current fallback semantics are canonical, and Android should fallback with an old token after unknown proactive refresh failures instead of immediately clearing session.

## Acceptance criteria

- [x] Android unknown proactive refresh failure plus old token sends the old token and does not notify refresh failure unless the fallback request later returns terminal 401.
- [x] Android refresh-client current token context binds failure reporting to the same token/session-generation snapshot.
- [x] Android network CI rejects Gradle init.d poisoning and uses an isolated Gradle user home for the final strict test step.
- [x] Gemini direct `upload, finalize` endpoints disable transient transport retry.
- [x] Android replay-safe upload snapshot capture deletes previous Mavio-owned marked snapshot directories and preserves unmarked directories.
- [x] Focused and integrated verification commands pass, except known dirty-tree guards when unrelated workspace changes are present.

## Completion notes

This issue is complete or superseded by later batch issues. Current Android tests cover fallback-token auth, terminal 401 reporting, Gemini disabled retry, and upload snapshot cleanup. Later remediation batches track any remaining CI trust hardening separately.

## Blocked by

None - can start immediately.
