# Network Red-Team Follow-Up Batch 2 Design

## Scope

Fix the latest multi-agent review findings that affect runtime behavior, CI trust, or cross-platform parity. This batch explicitly does not change URL, host, path, baseURL, upload-port validation, and does not add a hard cap for Gemini memory-backed uploads.

## Approach

Use the smallest existing internal seams:

- Keep auth generation safety inside existing `TokenRefreshFailureReportGate` / session generation APIs.
- Keep CI trust hardening inside workflow/validator scripts; do not add new dependencies.
- Keep parity changes symmetric when both platforms expose the same behavior.
- Prefer failing tests or validator probes first, then minimal implementation.

## Phases

1. Android CI trust hardening: prevent persistent shell state and env-expansion bypass from false-greening Gradle gates.
2. iOS refresh-client generation safety: ensure refresh-client terminal failures report with the flight's bound generation instead of a late fallback generation.
3. Android auth parity and runtime cleanup: bind invalidation emission to generation and preserve cancellation/fatal semantics during cleanup.
4. iOS commit authorization cancellation window: do not enter the non-cancellable commit point before authorization succeeds.
5. Test/coverage/fixture/CI polish: make proactive fixture tests use the real wrapped failure shape, compute package coverage over production sources, move iOS real-backend validator earlier, broaden critical coverage patterns, and advance Android's iOS pin with the paired iOS change.

## Non-Goals

- No public API expansion unless an existing internal interface cannot express the required safety.
- No URL/host/path/baseURL/input-defense changes.
- No Gemini memory-backed hard cap.
- No unrelated refactors.

## Acceptance Criteria

- Stale refresh failures cannot clear or notify for a newer session generation.
- Cancellation remains cancellation; JVM fatal errors are not suppressed into network errors.
- Gradle CI gates cannot be false-greened by persistent shell env mutation or unquoted env argument injection in the reviewed workflow.
- Coverage and fixture gates measure the intended production/contract behavior.
- Both iOS and Android targeted tests pass, and validators fail only at expected dirty-tree or pin-mismatch guards in the current workspace.
