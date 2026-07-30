Status: accepted

# Network Review Remediation Batch 7 Design

## Goal

Close the latest multi-agent review findings without changing the accepted Gemini memory-backed upload policy.

## Decisions

- Required GitHub checks must be verified as GitHub Actions checks, not only matching context names.
- The branch-protection verifier should cover the standalone Android network repository because it is an independent trust root.
- CI may run the remote branch-protection verifier as best-effort source evidence only when credentials are present; local source validation must still pass without repository-admin credentials.
- HTTP status retry fixtures must include pipeline-level coverage for representative plain, body, and upload replay paths.
- Upload progress initial `0.0` should be part of the shared runtime contract; Android already emits it, so iOS should emit it explicitly when a progress handler exists.
- Test-trust guards should prefer behavior or build-tool metadata over source-shape checks where practical.
- Gemini `Data`/`ByteArray` memory-backed upload remains documented as a small-payload API with no hard cap in this batch.

## Out of Scope

- URL, host, path, or baseURL input-defense changes.
- Remote GitHub settings mutation. Source code can verify and document required settings, but repository owners still apply settings.
- Gemini memory-backed upload hard cap.

## Acceptance Criteria

- Branch-protection verifier rejects required checks that are not bound to GitHub Actions source.
- Branch-protection verifier includes `LeoQingit/MavioNetworkAndroid`.
- Network CI config gate asserts the verifier is wired into CI in credential-gated best-effort mode.
- Retry HTTP status shared fixture pipeline tests cover plain GET, replay-safe body POST, and replay-safe upload POST on both platforms.
- iOS upload progress emits initial `0.0` before intermediate progress and terminal `1.0`.
- iOS login-required rendering has a behavior-oriented test for branch content/identifiers rather than relying only on source strings.
- Android validator self-tests fail closed when `MAVIO_REQUIRE_IOS_LOCAL_REPO=1` and the iOS checkout is missing.
- Stale tracker/docs entries are aligned with current behavior.
