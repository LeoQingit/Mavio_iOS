Status: ready-for-human
Labels: bug, hardening, tdd

## What to build

Fix the accepted July 8 network runtime red-team findings:

- Android replay-safe upload snapshot cleanup must preserve active concurrent snapshots.
- Android auth fallback semantics must remain aligned with the iOS fact standard: unknown refresh failure plus an old token falls back for the current request.
- iOS Gradle helper private temp directories must be cleaned on failure and interruption.

## Acceptance criteria

- [x] Fresh marked upload snapshot directories are not deleted by another upload capture.
- [x] Stale marked upload snapshot directories are still cleaned.
- [x] Unknown refresh failure with fallback token sends the fallback token without immediate failure reporting.
- [x] Fallback token followed by terminal 401 reports refresh failure once.
- [x] iOS Android-Gradle helper temp dirs are cleaned on success/failure/interruption paths.
- [x] Focused Android tests and script validators pass.

## Blocked by

None - can start immediately.

## References

- Spec: `docs/superpowers/specs/2026-07-08-network-runtime-red-team-fixes-design.md`
- Plan: `docs/superpowers/plans/2026-07-08-network-runtime-red-team-fixes.md`
