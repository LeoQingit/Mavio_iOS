Status: complete
Label: complete

## What to build

Restore iOS redirect fixture coverage proving blocked redirect response bodies are not retained.

## Acceptance criteria

- [x] Blocked redirect routes emit a non-empty body in the test fixture.
- [x] Returned body for blocked redirects remains empty according to shared fixture expectations.
- [x] Same-origin redirect cases remain stable and do not rely on timing.
- [x] Derived upload sessions also discard safely rejected redirect bodies.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testExplicitDelegateRejectedRedirectPreservesTerminalRedirectBody|NetworkPipelineTests/testSafelyRejectedRedirectBodyStillEnforcesResponseBodyLimit|RedirectPolicyContractFixtureTests'`.
- Red/green regression: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testDerivedUploadSessionRejectedRedirectBodyIsDiscarded`.
- `swift test --package-path Packages/MavioNetwork`.

## Blocked by

None - can start immediately.
