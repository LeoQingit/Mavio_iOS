Status: in-progress
Labels: bug, hardening, network, parity, tdd

# Network Red-Team Follow-Up Batch 4

## What to build

Fix the P1/P2 findings from the latest multi-agent review. The accepted product rule is:
protected endpoints with no current token must explicitly enter login-required on both iOS and Android.

Do not address deferred URL/host/path/baseURL input-defense work in this batch.

## Acceptance criteria

- [x] iOS and Android local CI trust roots include branch-protection verifier scripts and standalone `mavio-network` supply-chain files.
- [x] Branch-protection verifier checks CODEOWNERS review enforcement, not only required status contexts.
- [x] iOS overlapping public refresh-failure clear cannot lose session invalidation during the fallback generation await window.
- [x] iOS protected endpoint with no token marks login-required.
- [x] Android protected endpoint with no token marks login-required with the same observable semantics.
- [x] Cross-platform cancellation/close/retry parity findings are either fixed or explicitly contracted.
- [x] High-value source-shape tests gain behavior or fail-closed coverage where practical.
- [x] Focused tests pass for every changed behavior.

## Blocked by

Remote GitHub branch protection and CODEOWNERS enforcement are external repository settings. Local verifier changes can be implemented now; actual remote enforcement may require admin privileges.

## Completion notes

- Protected no-token semantics are app-layer behavior on both platforms: empty current-token auth context now triggers existing refresh-failure/login-required handling before throwing `invalidRequest`/`InvalidRequest`.
- iOS protected no-token handling is generation-bound: a stale no-token observation cannot clear a newer login committed before failure reporting.
- Android production auth invalidation no longer re-applies `UserCore.setLoginVC()` from the default external handler; the atomic clear is the source of truth for login-required state.
- Cross-platform close/retry parity findings were verified as existing contracts rather than reimplemented in this batch: borrowed owner close is locked by `2026-07-03-network-runtime-close-cancellation-contract.md`; commit-started close is covered by current focused tests in `NetworkWiringTests.swift`, `CoordinatedAuthSessionTests.swift`, `TokenRefreshCoordinatorTests.swift`, and Android `AppAuthSessionCoordinatorTest.kt`; `.automatic + .replaySafe` transient retry parity is locked by `2026-07-04-network-review-remediation-followup.md`.
- Android network CI validation now fails closed when `MAVIO_REQUIRE_IOS_LOCAL_REPO=1` requires a sibling/canonical iOS checkout and the checkout is missing. The configuration-only job stays structural; the unit job enables the strict checkout requirement after checking out canonical iOS fixtures.
- Large parser/TestKit hardening remains a residual follow-up in `2026-07-08-kotlin-source-audit-parser-hardening.md`; iOS close-before-external-invalidation durable-state semantics remain tracked in `2026-07-08-ios-auth-invalidation-close-window.md`.
