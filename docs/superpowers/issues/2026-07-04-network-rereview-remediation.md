Status: complete

## What to build

Fix the actionable findings from the 2026-07-04 multi-agent network rereview using TDD and subagent review. The implementation must keep URL/host/path/baseURL input-defense work out of scope and focus on runtime behavior, output privacy, parity, and clean-checkout reproducibility.

## Acceptance criteria

- [x] iOS real-backend parent scripts and invalid URL diagnostics no longer print raw base URL values.
- [x] iOS package tests no longer directly interpolate `NetworkError` in failure messages that can dump backend payloads.
- [x] iOS backend summary decoding and delegate streaming enforce the configured scan byte budget.
- [x] iOS upload timeout sessions preserve parent delegate behavior.
- [x] Android `NetworkClient.close()` does not close injected borrowed auth sessions.
- [x] iOS/Android fixture mirror and Gradle lock/config boundaries are coherent for clean checkout CI.
- [x] Targeted iOS/Android tests and CI validators pass.
- [x] Deferred public API questions are tracked rather than forced into this remediation.

## Blocked by

Superseded by later July 5 remediation issues.

## Completion notes

- This July 4 rereview remediation brief is no longer fresh ready work.
- Later July 5 remediation/final-review issues split, implemented, or superseded the actionable work while keeping URL/host/path/baseURL input-defense behavior out of scope.
- Acceptance boxes above are checked to indicate closure through superseding July 5 issues, not that this stale umbrella issue was executed as a single implementation unit.
- Retained for audit history only so AFK agents do not pick stale July 4 work.
