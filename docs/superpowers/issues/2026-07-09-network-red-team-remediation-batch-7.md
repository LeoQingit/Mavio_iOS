Status: complete

# Network Red Team Remediation Batch 7

## What to build

Resolve the latest multi-agent review findings while preserving the accepted policies: no URL/host/path/baseURL input-defense work and no Gemini memory-backed hard cap in this batch.

## Acceptance criteria

- [x] Branch-protection verifier proves required checks are bound to GitHub Actions source and includes the standalone Android network repository.
- [x] CI config validation requires a credential-gated branch-protection verifier step.
- [x] Retry HTTP status shared fixture pipeline coverage includes representative plain, body, and upload retry paths on iOS and Android.
- [x] iOS upload progress emits initial `0.0`, matching Android and the shared fixture.
- [x] Login-required rendering and Android gate ownership checks are less dependent on spoofable source-shape strings.
- [x] Android network CI validator self-test fails closed for missing iOS checkout when strict mode is requested.
- [x] Stale docs/issues are aligned with current Gemini replay and branch-protection context names.

## Completion notes

- iOS branch-protection verifier now requires GitHub Actions source binding and verifies iOS, Android parent, and standalone Android network repositories.
- iOS CI config includes a `Verify remote branch protection` step after source config validation and fails closed when `MAVIO_BRANCH_PROTECTION_READ_TOKEN` is missing.
- Branch-protection verification fails closed if ruleset reads fail, and CODEOWNERS validation now evaluates the last matching rule instead of accepting any earlier trusted owner line.
- Retry HTTP status fixtures now pipeline-test plain GET, replay-safe POST body, and replay-safe upload, including payload assertions for body/upload paths.
- iOS upload progress starts at `0.0` explicitly before transport progress while queued delivery still coalesces non-initial intermediate progress to the latest value.
- Android Gradle smoke tests now assert Gradle-injected task graph properties in addition to source guards.
- Android validator self-tests clear inherited iOS env for fixtures and fail closed in strict missing-checkout mode.
- Gemini memory-backed upload remains uncapped by accepted policy.

## Blocked by

None for source edits. Remote GitHub settings remain HITL repository-owner work.
