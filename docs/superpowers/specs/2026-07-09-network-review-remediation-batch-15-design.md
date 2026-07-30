# Network Review Remediation Batch 15 Design

## Scope

This batch fixes the accepted findings from the latest multi-agent review. It deliberately excludes proactive-refresh retry amplification, TLS pinning, retained HTTP error bodies, URL/host/path/baseURL input-defense, and Gemini memory-backed upload hard caps.

## Design

Auth final revalidation remains app-layer behavior. Any token returned from the app auth coordinator must be checked against current local session state immediately before being handed to request construction. Login-required wins, a missing protected token reports login-required once, a newer current token replaces an older returned token, and an expired replacement token under reuse-if-valid forces refresh. Android should match the iOS app-layer semantics.

CI required-test evidence should be based on machine-readable exact test cases. The SwiftPM package gate will still run the whole package test suite, then rerun required tests individually, but each required rerun must produce xUnit and the shell guard must verify the exact classname/name with no skipped/failure/error result. Validator probes must reject stdout marker spoofing.

Fixture schema checks should fail closed for unknown top-level or case-level keys. This does not change fixture content semantics; it prevents adding a new shared contract field without each platform explicitly consuming or rejecting it.

Logout should expose a high-level app sign-out API rather than changing the generic `send` method. The API sends `MavioAuthAPI.signOut()` and then clears local session state to login-required on 2xx success or already-invalid server session, with generation checks preventing stale auth commits from restoring old tokens.

File upload progress should parse file size through `NSNumber.int64Value` so Foundation attributes work across platforms.

Issue metadata cleanup is mechanical: canonicalize status values and add missing top-level status fields so issue-driven agents see the correct queue.

## Testing

Use TDD vertical slices:
- iOS XCTest for refreshed-token login-required and newer-login races.
- Android unit tests mirroring refreshable final revalidation behavior.
- Shell/Ruby validator probes for xUnit required-test evidence and stdout spoof rejection.
- SwiftPM fixture loader tests for unknown key rejection and required manifest/hash filters.
- App XCTest for high-level sign-out local clear and stale commit protection.
- SwiftPM upload progress test for file attribute size fallback.
- Metadata validator or source check for issue status normalization.
