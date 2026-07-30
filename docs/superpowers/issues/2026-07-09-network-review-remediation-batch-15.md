Status: ready-for-human
Labels: network, p1, parity, ci, test-trust

## What to build

Fix the accepted findings from the latest multi-agent review batch while keeping the explicitly deferred items out of scope.

Out of scope:
- Transport retry proactive-refresh amplification.
- Production TLS pinning policy.
- HTTP error retained body policy.
- URL/host/path/baseURL input-defense work.
- Gemini memory-backed upload hard cap.

## Acceptance criteria

- [x] iOS never returns a refreshed auth token after local session state changed to login-required or a newer login before token return.
- [x] Android refreshable auth token access performs the same final local-session revalidation as iOS.
- [x] SwiftPM required-test proof uses machine-readable exact test evidence instead of human stdout markers.
- [x] Required SwiftPM filters include auth replay and fixture manifest/hash regression tests.
- [x] Shared fixture decoding fails when contract JSON contains unknown fields that would otherwise be ignored.
- [x] Sign-out has a high-level app API that clears local auth/session state after server sign-out succeeds or the server session is already invalid.
- [x] File-backed upload progress can derive expected bytes from real file attributes.
- [x] Active issue metadata no longer uses non-canonical `Status: done` and active issues have a top-level `Status:`.
- [x] Android close-after-authorized-refresh-commit still returns the committed token instead of cancelling the original caller.
- [x] Android refresh-client current-token path checks close after reading the local token snapshot.
- [x] Android app login commit uses a captured session generation so stale auth responses cannot overwrite newer login state.
- [x] Fixture schema validation rejects unknown nested object keys, not only envelope/case top-level keys.

## Blocked by

None - can start immediately.

## Verification note

Focused runtime, fixture, and CI-script tests for the changed areas passed during the batch. Full `Scripts/validate-network-ci-config.rb` execution may still fail in a dirty remediation worktree because its dirty-tree guard intentionally rejects local network truth files that are not yet part of a clean CI checkout. Treat that as a merge-readiness signal, not as a contradiction of the focused test results.
