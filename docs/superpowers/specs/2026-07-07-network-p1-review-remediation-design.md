# Network P1 Review Remediation Design

## Context

The 2026-07-07 multi-agent review found four confirmed P1 issues:

- Android reactive 401 direct-adapter refresh failures can be converted to terminal Unauthorized.
- Android standalone CI is pinned to a stale iOS fixture commit.
- GitHub remote branch protection is not enforcing the documented required checks.
- iOS real-backend simulator verification-code files can survive a timeout between creation and cleanup marker registration.

URL, host, path, and baseURL input-defense items remain out of scope for this pass.

## Design

Fix each issue as a narrow vertical slice with observable regression coverage.

For Android reactive 401, preserve the existing public API and replay gate. The direct `AuthSessionRefreshing` path should match the coordinated path for refresh transport failures: cancellation and fatal JVM errors still escape, Unauthorized refresh failures remain terminal Unauthorized with auth failure reporting, and non-Unauthorized `NetworkError` refresh failures are surfaced to callers instead of being masked as the protected request's 401.

For Android fixture parity, update the Android root pin to the reviewed iOS root commit and extend CI validation so the checked-out canonical fixture directory must contain the manifest and fixtures Android tests require.

For iOS real-backend cleanup, make the simulator secret path deterministic before writing the file, register or print the cleanup marker before the file can contain the secret, and keep the existing parent cleanup path.

For branch protection, configure remote GitHub branch protection or rulesets for both `main` branches with the documented required checks and verify with the existing script.

## Testing

- Add Android unit coverage for direct reactive 401 refresh `NetworkError.RequestFailed`.
- Add Android CI config validation coverage for required canonical fixture names.
- Add iOS script validator coverage that the simulator cleanup marker is emitted before the secret write command.
- Run the branch-protection verifier after applying remote configuration.

## Non-Goals

- No public API changes.
- No URL/host/path/baseURL input-defense changes.
- No change to replay eligibility rules.
- No attempt to make the manual real-backend workflow a PR-required check.
