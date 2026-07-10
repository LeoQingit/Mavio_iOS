# Network Runtime Review Remediation Design

## Scope

This batch addresses runtime behavior and CI trust findings from the latest multi-agent review:

- Android auth refresh fallback must match the current iOS behavior: if proactive refresh fails with an unknown non-network error but an old access token is still available, the current request uses the old token. Session clearing and login-required notification are deferred until a later terminal 401 path proves the token cannot be used.
- Android refresh-client failure gates must bind to the same token/session-generation snapshot used for the request.
- Android CI Gradle gates must not be bypassable through persistent Gradle init scripts under `HOME` or `GRADLE_USER_HOME`.
- Gemini direct `upload, finalize` endpoints must not get automatic transient replay.
- Android upload replay snapshot cleanup must remove previous process-owned snapshot directories before new capture while preserving unmarked caller directories.

URL, host, path, and baseURL input-defense work remains out of scope for this batch.

## Decisions

Android auth fallback uses iOS as the canonical semantic. The framework will not notify refresh failure or clear session solely because proactive refresh hit an unknown non-network error when a fallback token exists. Fatal VM errors and cancellation still escape immediately. Empty-token cases still report refresh failure and preserve the original error.

The refresh-client TOCTOU is closed by adding a single atomic store snapshot that returns token plus session generation under one lock. `AppAuthSessionCoordinator.currentAccessTokenContextForRefreshClient()` binds the failure gate to that snapshot generation.

CI hardening isolates the Gradle home used by the final network test step and teaches validators to reject workflow writes to Gradle init directories or unsafe Gradle home overrides.

Gemini direct finalize upload disables transient transport retry. File-backed payloads can remain replay-safe for 401 refresh replay, but transport-level transient replay is disabled for the non-idempotent finalize command.

Upload replay snapshot cleanup deletes only directories marked as Mavio-owned snapshots before capture. Unmarked directories remain untouched.

## Test Strategy

Tests are behavior-first:

- Android network pipeline tests prove unknown proactive refresh failure with a fallback token sends the old token and does not report failure, and that a fallback 401 reports once.
- App auth tests prove refresh-client failure gates use the same generation as the token snapshot.
- Workflow validator tests fail on Gradle init.d poisoning and pass only when Gradle home is isolated.
- Gemini endpoint tests assert `upload, finalize` has disabled transport retry.
- Upload replay snapshot tests assert old marked directories are cleaned and unmarked directories survive.
