# Network Runtime Hardening Batch Design

## Goal

Close the current high-priority runtime and HITL logging risks without changing public API or revisiting deferred URL/host/path/baseURL input-defense work.

## Scope

This batch fixes five runtime/governance issues:

- iOS app refresh client lifecycle races caused by an unlocked mutable refresh-client box.
- iOS shared managed-session ownership between the main client and refresh client.
- iOS `ManagedURLSession` close/send task-creation race.
- iOS and Android upload-file replay fingerprint hashing cancellation latency.
- Cross-platform real-backend script redaction gaps for Android instrumentation file arguments and cleanup markers.

This batch does not change:

- Refresh retry policy for terminal refresh errors.
- Gemini memory-backed upload hard limits.
- Android binary/reflection ABI policy.
- URL/host/path/baseURL input-defense behavior.
- Document-only parity items such as X-App-Time precision and redirect hop count.

## Design

### HITL Redaction

`run-cross-platform-network-tests.sh` will redact camelCase Android instrumentation file arguments (`mavioVerificationCodeFile` and `mavioRealBackendVerificationCodeFile`) the same way it redacts environment-style verification-code file names. The phase-log path in failure summaries will be printed as a basename.

Cleanup marker preservation will become strict. Only well-formed marker lines are passed through for parent collection; malformed marker-like lines go through normal redaction. The validator will include behavior probes for valid marker preservation, malformed marker redaction, and camelCase file argument redaction.

### iOS Refresh Client Lifecycle

`RefreshClientBox` will become a small locked box. Reads, writes, close, and clear happen through methods, not direct mutable access. This removes the `@unchecked Sendable` data race while preserving the existing app-facing behavior.

The refresh client will borrow the app-created managed session. The main client remains the owner of a created session, while the refresh client shares it without invalidating it on coordinator close. Closing the coordinator still closes refresh-owned state and clears the box, but it must not invalidate the main client's session.

### iOS ManagedURLSession Close/Send Race

Task creation for managed URL sessions will go through the existing invalidation lock. If the session is not active, task creation throws `NetworkError.invalidRequest` instead of calling task-creation APIs on an invalidated `URLSession`. This makes close/send races return a normal Swift error instead of depending on URLSession behavior.

### Upload Fingerprint Cancellation

The upload replay snapshot fingerprint `sha256` loops will check cancellation between chunks on both platforms. This preserves the current snapshot semantics and file integrity checks while making cancellation cooperative during large-file hashing.

## Testing

- Script validator probes for camelCase verification-code file redaction, strict marker preservation, malformed marker redaction, and basename-only failure context.
- iOS app tests for concurrent refresh-client close/load and borrowed refresh session ownership.
- iOS package tests for managed-session task creation after invalidation and close/send race behavior where feasible.
- iOS and Android upload snapshot tests that cancel during fingerprint hashing, not only during file copy.

## Risks

The iOS close/send race touches low-level URLSession task creation. The change must keep delegate registration order intact: create task, register collector, then resume through the existing collector path.

The upload fingerprint cancellation change must not weaken replay-safety fingerprint semantics. It only adds cancellation checks between reads.
