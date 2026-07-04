# Android Response Collection Cancellation

Status: complete
Label: complete

## Parent

2026-07-03 multi-agent dual-platform network runtime review.

## What to build

Make Android response body collection observe cancellation while reading synthetic or fast local response bodies, not only socket-level cancellation.

## Acceptance criteria

- [x] A cancellation during `ResponseBodyCollector.collect` stops collection before all synthetic chunks are read.
- [x] The response body is closed on cancellation.
- [x] No terminal upload progress or success result is delivered after cancellation wins.
- [x] Existing response body limit and close tests remain green.

## Blocked by

None - can start immediately.

## Completion notes

- `ResponseBodyCollector.collect` now accepts an internal cancellation predicate and checks it before each read and after each chunk.
- `OkHttpNetworkTransport` passes call/completion state into collection so coroutine cancellation or transport close can interrupt fast synthetic response bodies.
- Added a synthetic pausing response body test that cancels during response collection, verifies body close, verifies not all chunks were read, and verifies no terminal upload progress.

## Verification

- Android: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew test --rerun-tasks --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection' --tests 'com.mavio.network.OkHttpTransportTest.diagnostic capped exempt status stops reading unknown length body' --tests 'com.mavio.network.OkHttpTransportTest.diagnostic cap reports actual read bytes instead of known content length'` passed.
- Subagent spec review passed.
- Subagent code-quality review found no Critical or Important issues; minor timeout ergonomics was fixed with a real-time `Dispatchers.Default` timeout.
