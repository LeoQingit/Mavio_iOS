# iOS Transient Retry Budget Pre-Sleep

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 multi-agent network runtime parity review.

## What to build

Make iOS transient transport retry reject over-budget backoff delays before entering the retry sleeper, matching the existing HTTP status retry budget guard and Android logical-budget behavior.

## Acceptance criteria

- [x] iOS transient transport retry does not sleep when the selected backoff delay exceeds the remaining resource budget.
- [x] iOS surfaces the original transient request failure when the retry is rejected for budget reasons.
- [x] iOS still retries transient transport failures when the selected backoff delay fits the remaining resource budget.
- [x] HTTP `429`/`503` retry behavior is unchanged.
- [x] No Android production code changes are made.
- [x] Focused iOS package tests pass.

## Design

`docs/superpowers/specs/2026-07-01-ios-transient-retry-budget-pre-sleep-design.md`

## Blocked by

None - can start immediately.

## Completion notes

- `TransportRetryPolicy.decision(for:error...)` now accepts an optional remaining budget and rejects transient retry delays that do not fit.
- `EndpointPipeline` passes the current remaining retry resource budget into both transient retry catch branches before sleeping.
- Added policy-level and pipeline-level tests for over-budget transient retry rejection.
- Shared retry fixtures were not changed because this is an iOS runtime guard over existing policy behavior.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeGetTransientRetryDoesNotSleepWhenDelayExceedsRemainingResourceBudget` failed before implementation because the retry sleeper was called once.
- GREEN focused: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testTransportRetryPolicyKeepsAutomaticGetPlainTransientRetryBehavior --filter NetworkPipelineTests/testReplaySafeGetTransientRetryDoesNotSleepWhenDelayExceedsRemainingResourceBudget`
- GREEN regression: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests`
