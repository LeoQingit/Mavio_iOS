Status: ready-for-agent

## What to build

Close the latest source-controlled auth runtime and test-trust findings across iOS and Android. Terminal refresh-failure clearing must atomically produce login-required state, cancelled iOS refresh waiters must release after commit begins, iOS real-backend proof must use structured XCTest results, Android transport must close unclaimed responses, Android terminal 401 must preserve the primary `Unauthorized` error, and Android local CI validation must reject sibling iOS checkout drift.

Do not implement URL/host/path/baseURL/upload-port defense changes. Do not add a Gemini memory-backed upload hard cap in this issue.

## Acceptance criteria

- [ ] iOS terminal refresh-failure clearing cannot clear a newer session without ending in login-required state.
- [ ] Android terminal refresh-failure clearing uses the same atomic clear-and-require-login semantics.
- [ ] iOS token refresh waiters cancelled after commit begins resume with `CancellationError` without cancelling the underlying commit.
- [ ] iOS real-backend XCTest proof uses structured `.xcresult` data for the exact lifecycle test and rejects forged log-only evidence.
- [ ] Android OkHttp closes responses if collection setup fails before ownership transfers to the collector.
- [ ] Android terminal 401 callers still observe `Unauthorized` if cleanup or invalidation side effects fail.
- [ ] Android network CI validator fails when a present sibling iOS checkout `HEAD` differs from `.github/network-ci/ios-ref.txt`.
- [ ] Targeted tests and validators pass, with dirty-tree guard stops reported separately.

## Blocked by

None for source edits. Android branch protection and immutable required-check trust remain human-owned GitHub settings work.
