## What to build

Fix the actionable findings from the 2026-07-04 multi-agent network rereview using TDD and subagent review. The implementation must keep URL/host/path/baseURL input-defense work out of scope and focus on runtime behavior, output privacy, parity, and clean-checkout reproducibility.

## Acceptance criteria

- [ ] iOS real-backend parent scripts and invalid URL diagnostics no longer print raw base URL values.
- [ ] iOS package tests no longer directly interpolate `NetworkError` in failure messages that can dump backend payloads.
- [ ] iOS backend summary decoding and delegate streaming enforce the configured scan byte budget.
- [ ] iOS upload timeout sessions preserve parent delegate behavior.
- [ ] Android `NetworkClient.close()` does not close injected borrowed auth sessions.
- [ ] iOS/Android fixture mirror and Gradle lock/config boundaries are coherent for clean checkout CI.
- [ ] Targeted iOS/Android tests and CI validators pass.
- [ ] Deferred public API questions are tracked rather than forced into this remediation.

## Blocked by

None - can start immediately.
