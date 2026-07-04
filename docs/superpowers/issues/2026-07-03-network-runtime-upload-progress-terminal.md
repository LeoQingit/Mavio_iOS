# Network Runtime Upload Progress Terminal Delivery

Status: complete
Label: complete

## Parent

2026-07-03 multi-agent dual-platform network runtime review.

## What to build

Make upload progress terminal delivery a strong dual-platform contract: successful upload endpoints emit final `1.0` after response decoding succeeds, while failure, cancellation, HTTP status failure, and decode failure do not emit final `1.0`.

## Acceptance criteria

- [x] iOS queued upload progress receives final `1.0` after successful endpoint decode.
- [x] iOS failure/cancellation paths still suppress final `1.0`.
- [x] Android focused tests confirm the same strong contract.
- [x] Tests cover the queued callback case that previously dropped final progress.

## Blocked by

None - can start immediately.

## Completion notes

- Added `NetworkProgressRelay.emitTerminal(queue:)` so endpoint-approved terminal success progress captures the active handler before queued dispatch and is not dropped by `NetworkClient.send` cleanup.
- Switched `EndpointPipeline.emitUploadCompletionIfNeeded` to use the terminal path only after successful response decoding.
- Updated queued upload progress tests for upload data/file and suspended-queue success to expect final `1.0`; cancellation/failure queued tests still assert no progress after drain.
- Android already had matching pipeline tests for terminal `1.0` after decode success and no terminal progress on decode failure/cancellation.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testQueuedUploadProgressEmitsFinalOneAfterSuccess` failed before implementation with missing final `1.0`.
- GREEN: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testQueuedUploadProgressEmitsFinalOneAfterSuccess --filter NetworkPipelineTests/testUploadDataProgressCallbackRunsOnConfiguredQueue --filter NetworkPipelineTests/testUploadFileProgressCallbackRunsOnConfiguredQueue --filter UploadProgress` executed 15 related tests, 0 failures.
- Subagent spec review initially found two stale assertions; after fix, re-review passed.
- Subagent code-quality review found no Critical or Important issues; minor wording/API-surface suggestions were applied.
