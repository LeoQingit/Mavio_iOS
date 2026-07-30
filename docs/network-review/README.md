# Network Review Documentation Index

Last reconciled: 2026-07-23

This directory contains review records and follow-up checklists. Treat older review documents as audit history unless this index points to them as current source of truth.

## Current Sources Of Truth

- Runtime architecture: `docs/network-architecture/README.md` and the source under `Packages/MavioNetwork/Sources/MavioNetwork`.
- iOS package tests: `Packages/MavioNetwork/Tests/MavioNetworkTests`.
- App wiring tests: `MavioTests/NetworkWiringTests.swift`.
- Cross-platform fixture contracts: `Packages/MavioNetwork/Tests/MavioNetworkTests/*ContractFixtureTests.swift` and the shared fixture files referenced by those tests.
- Active local issue tracker: `docs/superpowers/issues/`.

## Historical Review Records

- `2026-06-28-three-round-network-review.md` is a point-in-time synthesis of the first three review rounds. It is useful for audit context, but several entries have since been resolved, deferred, or split into child issues.
- `2026-06-28-missing-test-checklist.md` is a point-in-time test backlog. Items marked complete or deferred in that file are historical notes, not new work instructions.
- `2026-06-30-multi-agent-strict-review.md` is the point-in-time six-agent strict review. Start with its 2026-07-01 resolution table before treating any listed finding as active work.
- `docs/superpowers/specs/2026-06-25-android-network-port-design.md` and `docs/superpowers/plans/2026-06-25-android-network-port.md` describe the initial Android port before the sibling Android repo existed.
- `docs/superpowers/issues/2026-06-25-android-network-*.md` initial Android port slices are retained as original slice history. They are marked superseded by the implemented Android port and later parity/strict-review verification.
- `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md` and `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md` are a historical parity batch; timeout policy later changed.
- `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md` and `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md` predate later CI and coverage-gate hardening.
- `docs/superpowers/specs/2026-06-28-network-upload-timeout-profiles-design.md`, `docs/superpowers/plans/2026-06-28-network-upload-timeout-profiles.md`, `docs/superpowers/specs/2026-06-29-ios-networkclient-owned-session-lifecycle-design.md`, and `docs/superpowers/plans/2026-06-29-ios-networkclient-owned-session-lifecycle.md` are retained as design/execution history after implementation.
- iOS app-created `NetworkClient` session ownership is closed by `docs/superpowers/issues/2026-07-06-round4-phase-2-ios-app-owned-session-ownership.md`; the older owned-session lifecycle files are historical records.

## Reconciled Follow-Ups

These governance follow-ups were split out of `docs/superpowers/issues/2026-06-24-network-test-documentation-governance-followup.md`:

- `docs/superpowers/issues/2026-06-29-network-source-shape-tests-behavior-conversion.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-streaming-stop-determinism.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-compile-probe-timeout-cleanup.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-stale-docs-state-reconciliation.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-upload-optimized-background-session-docs.md` - closed.
- `docs/superpowers/issues/2026-06-30-network-review-docs-drift-dr1-dr4.md` - closed.

## 2026-06-30 Current Review State

The 2026-06-30 strict review corrected several conservative stale conclusions from the older review records:

- DR1: Query raw-byte parity is aligned. The shared query fixture rejects `platformDifferenceReason` and asserts equal iOS/Android expected query bytes.
- DR2: iOS upload progress no longer emits intermediate exact `1.0`; regular progress is capped below terminal completion.
- DR3: Upload long-timeout profiles are production-wired for GCS and Gemini upload endpoints on both platforms.
- DR4: `Mavio/Requests/UploadURLValidator.swift` exists and is referenced by GCS/Gemini upload requests. The remaining missing-port-check concern is SEC-F02 and stays in the URL/host/path/baseURL input-defense deferral backlog.
- RETRY-CAP: No fourth global-attempt cap has been added. Current boundedness is intentional and comes from the existing transport/HTTP retry attempt budget, the single 401 auth replay guard, and the per-request timeout budget. Composite 503 -> 401 -> transient-failure tests cover this boundary on both platforms.

## 2026-07-01 Strict Review Closure State

The 2026-06-30 strict review findings were routed as follows:

- F1, SEC-F01, T1, T2, M1, M2, M3, M5, FRM-1, DEC-1/ERR-1, and DR1-DR4 are closed by later implementation, contract hardening, accepted-risk documentation, or review-doc reconciliation issues.
- F2 remains an accepted caller-owned `.replaySafe` risk rather than a runtime idempotency-key guard.
- SEC-F02 and adjacent URL/host/path/baseURL hardening remain explicitly deferred for this runtime/parity batch.
- Remaining Low/Info findings are not release-blocking unless a later review promotes them with fresh code evidence.

## 2026-07-06 Current Review State

Completed first-round cross-repo pin verification is recorded in `docs/superpowers/issues/2026-07-06-network-review-phase-9-final-verification.md`. Later verification records are:

- Round 3 final verification and pin refresh: `docs/superpowers/issues/2026-07-06-round3-phase-5-final-verification.md`
- Round 4 remediation final verification: `docs/superpowers/issues/2026-07-06-round4-phase-6-final-verification.md`
- P2 follow-up final verification: `docs/superpowers/issues/2026-07-06-network-review-p2-followup-final-verification.md`

Current cross-repo CI pin files contain the exact counterpart refs:

- iOS: `.github/network-ci/android-ref.txt`
- Android: `.github/network-ci/ios-ref.txt`

Each completed final verification phase refreshes its counterpart refs to the latest substantive commits for that phase. Pin-only, ledger-only, or docs-only commits after a refresh do not recursively force another cross-repo pin update unless they change shared fixtures, runtime behavior, or CI enforcement; later remediation rounds perform their own final refresh. Read the pin files for current exact SHAs instead of copying static refs into this index.

Local targeted test success and full CI-validator success are different signals. In a dirty remediation worktree, focused tests may pass while `Scripts/validate-network-ci-config.rb` intentionally fails at its dirty-tree guard because the clean CI checkout would not contain the same staged/untracked network truth files. Treat that dirty-tree failure as a merge-readiness blocker, not as evidence that the targeted runtime fix failed.

Human-owned release gate setup is still open outside the codebase: Android private-repo checkout credentials, required GitHub status checks/rulesets, and real-backend verification secrets must be configured by repository owners before these gates can be claimed as enforced in GitHub. The current HITL backlog is split into:

- `docs/superpowers/issues/2026-06-27-android-ci-cross-repo-checkout-secrets.md`
- `docs/superpowers/issues/2026-06-27-network-test-github-actions.md`
- `docs/superpowers/issues/2026-06-28-network-unit-required-release-gate.md`
- `docs/superpowers/issues/2026-07-03-network-review-hitl-governance-and-public-api.md`
- `docs/superpowers/issues/2026-07-06-hitl-github-required-checks.md`
- `docs/superpowers/issues/2026-07-06-hitl-standalone-android-network-ci.md`
- `docs/superpowers/issues/2026-07-06-hitl-production-certificate-pinning-policy.md`
- `docs/superpowers/issues/2026-07-06-hitl-unpinned-external-https-api-policy.md`

## Required Branch Protection

This section defines the ordinary pull-request merge policy. It does not claim that
classic administrator enforcement, emergency paths, or ruleset bypass actors are
covered by this verifier.

The following branches must be protected in GitHub:

- `LeoQingit/Mavio_iOS/main`
- `LeoQingit/Mavio_Android/main`
- `LeoQingit/MavioNetworkAndroid/main`

iOS `main` must require these App and network checks before an ordinary pull-request merge:

- `App deterministic unit gate`
- `App coverage baseline`
- `Network CI config gate`
- `iOS unit gate`
- `iOS coverage artifacts`
- `Android JVM unit gate`

`Cross-platform real backend` is a manual `workflow_dispatch` release/HITL gate. It must pass before release sign-off when real-backend validation is required, but it must not be configured as a PR-required branch-protection context because it does not run on pull requests.

Android `main` must require its repo-local network checks before merge:

- `android-network-ci-configuration`
- `android-network-unit`

The standalone Android network repository must require the same repo-local network checks before merge:

- `android-network-ci-configuration`
- `android-network-unit`

Maintainers can verify the current remote configuration from an authenticated checkout with:

```bash
Scripts/verify-branch-protection.sh
```

This verifier is read-only: it queries branch protection, active rulesets, and the `main` branch CODEOWNERS file, but never changes remote settings. If it reports missing protection, required checks, up-to-date-branch policy, CODEOWNERS review, or trust-root ownership, a repository owner must update the repository ruleset or branch protection settings through GitHub UI/API before treating the gates as enforced. The script accepts both classic branch protection and active branch rulesets that target `main`, but required checks must be bound to GitHub Actions rather than any-source context names.

As of the read-only verification on 2026-07-23, `LeoQingit/Mavio_iOS/main` is missing the required `App deterministic unit gate` context (and the verifier stops at the first missing requirement). A separate read-only query also reports classic branch protection `require_code_owner_reviews=false`, with no active `main` ruleset supplying that requirement. Therefore the App deterministic unit and coverage jobs are repository policy but are not yet enforced for ordinary pull-request merges, and trust-root ownership is not yet enforced at review. This is an explicit HITL blocker: a repository owner must add both `App deterministic unit gate` and `App coverage baseline`, require branches to be up to date, require CODEOWNERS review, and then rerun `Scripts/verify-branch-protection.sh` until it succeeds.

Gemini `Data`/`ByteArray` memory-backed upload overloads remain intentionally uncapped in source code. They are documented as small-payload APIs; large Gemini uploads should use file-backed overloads. Add an endpoint-level hard cap only if production memory evidence shows the documentation-only guard is insufficient.

Transport retry can still repeat proactive auth refresh work when auth service instability overlaps with 429/503 retryable responses. This is accepted for now and tracked in `docs/superpowers/issues/2026-07-09-accepted-risk-transport-retry-proactive-refresh-amplification.md`; do not add a heavier auth state machine in the current parity batch.

HTTP error objects still retain a bounded response body for diagnostics. Redaction/minimization beyond the current bounded retention is a deferred product/security policy decision tracked in `docs/superpowers/issues/2026-07-09-deferred-http-retained-body-policy.md`; do not implement retained-body policy changes in the current parity batch.

Production certificate/SPKI pinning is not enabled. iOS configures explicit TLS version bounds and DEBUG-only proxy trust controls. Android relies on platform/OkHttp TLS defaults unless a future HITL decision adds explicit connection specs or pinning. Production pinning remains blocked by the canonical HITL issue `docs/superpowers/issues/2026-07-06-hitl-production-certificate-pinning-policy.md`; the older `docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md` issue is superseded by it.

Resolved governance decisions and completed security-log hardening are tracked separately from the open HITL backlog:

- `docs/superpowers/issues/2026-07-06-hitl-upload-data-payload-limit-policy.md`
- `docs/superpowers/issues/2026-07-06-governance-upload-memory-phase-4-gemini-memory-backed-docs.md`
- `docs/superpowers/issues/2026-07-06-round4-phase-1-real-backend-secret-log-hardening.md`
- `docs/superpowers/issues/2026-07-06-runtime-followup-real-backend-log-metadata-policy.md`

Real-backend phase logs now retain only redacted cleanup marker status. Parent cleanup still parses raw child marker values transiently so it can remove simulator/device secret files, then `Scripts/run-cross-platform-network-tests.sh` redacts simulator IDs, Android serials, and secret-file paths before phase logs can be tailed or uploaded. `Scripts/validate-network-ci-config.rb` has a behavior probe for that parse-then-redact flow.

## Intentional Deferrals

The following areas are not stale accidentally; they are deferred by explicit decision and should not be treated as missed fixes:

- URL/host/path/baseURL input-defense hardening, tracked by `docs/superpowers/issues/2026-06-28-network-deferred-url-input-defense-backlog.md`.
- Redirect hop-count parity and `X-App-Time` raw formatting parity remain documented differences until the relevant runtime-contract issue is reopened.
- Upload optimized profiles are finite foreground timeout profiles, not true background transfer APIs. True background upload support would require persisted URLSession task ownership, delegate restoration, app relaunch handling, and explicit lifecycle bookkeeping.
