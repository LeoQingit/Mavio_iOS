# Network Rereview Follow-Up Hardening Design

Status: approved

## Context

The July 5 multi-agent review found no Critical issues and no code-runtime High issues. The only High was documentation drift: an older strict-review document still described TLS pinning as an active symmetric runtime control, while the current state keeps production certificate/SPKI pinning blocked on human security approval.

This batch stays within the runtime/parity scope. URL, host, path, and baseURL input-defense hardening remains deferred and is not part of this design.

## Goals

- Correct review documentation so TLS version constraints and DEBUG proxy trust are not represented as production certificate/SPKI pinning.
- Stop iOS raw `URLSession.bytes` fallback transfers when local response-body limits terminate collection early.
- Reduce Android direct file-upload TOCTOU risk without adding a broad public API or forcing all large uploads through eager in-memory reads.
- Tighten Android retry-budget behavior so a retry delay cannot consume the remaining logical budget when no retry attempt can start.
- Strengthen the highest-value test and CI guardrails without adding broad speculative infrastructure.
- Keep iOS auth close/drain and production TLS pinning as explicit HITL/API-security decisions rather than silently changing public lifecycle semantics.

## Non-Goals

- Do not implement TLS pinning until official pins, backup pins, rotation, rollback, and failure behavior are approved.
- Do not change URL/host/path/baseURL validation policy.
- Do not add iOS public `closeAndDrain()` or change auth ownership semantics in this batch.
- Do not snapshot every upload file unconditionally unless the upload is already replay-safe or the endpoint opts into that existing mechanism.

## Design

### Documentation State

Update `docs/network-review/README.md` and `docs/network-review/2026-06-30-multi-agent-strict-review.md` with a current-state override:

- TLS 1.2/1.3 constraints are active.
- DEBUG-only proxy trust remains debug-only.
- Production certificate/SPKI pinning is not enabled and remains blocked by `2026-07-05-network-tls-pinning-hitl-decision.md`.

Also clean stale issue/plan metadata where a completed issue conflicts with unchecked acceptance criteria or a historical plan points at a non-existent iOS script.

### iOS Raw Bytes Early Termination

`ManagedURLSession` has a raw fallback path when no delegate router is attached. The fallback uses `urlSession.bytes(for:)`. Any local terminal branch that stops reading before EOF must call `bytes.task.cancel()` before throwing or returning.

Implementation should be small and local: call `bytes.task.cancel()` at the three early-failure sites, with tests proving the underlying task is cancelled when content-length or streaming limits are exceeded.

### Android Direct File Upload TOCTOU

Android already snapshots `UploadFile` when `EndpointReplayRules.allowsReplay(endpoint)` is true. Gemini direct file upload currently stays non-replay-safe and therefore streams the caller path directly. To preserve large-file behavior and parity, do not globally snapshot non-replay uploads.

Instead, make the app-level Gemini direct file upload opt into the existing replay-safe snapshot mechanism on both platforms. This reuses current fingerprint/snapshot cleanup logic, aligns iOS and Android, and avoids introducing a new upload ownership API.

### Android Retry Delay Budget

Before sleeping for a transport or HTTP-status retry, the pipeline should verify that at least a minimal retry attempt budget remains after the delay. If `delay >= remainingLogicalBudget`, fail fast with the original error/HTTP response path instead of sleeping and then discovering the retry cannot start.

Use existing logical-deadline helpers; do not add a separate public retry policy type.

### Test And CI Guardrails

Strengthen only targeted guardrails:

- Add behavior tests for iOS raw bytes cancellation.
- Add Gemini direct file upload tests that prove the app endpoint opts into replay-safe snapshot behavior on both platforms.
- Add Android retry budget tests for delay equal to remaining budget.
- Replace or supplement source-string logger tests with a small behavior-level formatter/sink test where feasible.
- Expand Android critical Jacoco include list to cover runtime classes already under focused tests.
- Decide real-backend workflow policy in docs: keep manual release gate unless a schedule/label trigger is explicitly approved.

## HITL Items

- TLS pinning remains blocked on security/product approval.
- iOS auth close/drain remains blocked on API/lifecycle decision. The current issue stays open as the place to decide whether iOS should expose a close/drain equivalent, implement an app-owned internal gate, or document current semantics.

## Verification

- TDD red/green per behavior change.
- iOS SwiftPM tests for `NetworkSession` raw bytes cancellation and retry/upload fixtures.
- iOS app `NetworkWiringTests` for Gemini upload and logger behavior.
- Android Gradle focused tests for Gemini upload endpoint replay policy, retry budget, and coverage/source guards.
- CI validators for iOS, Android, dependency verification, and fixture mirror.
- Final read-only multi-agent review.
