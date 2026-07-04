Status: complete

## What to build

Tighten tests and public/internal API semantics around progress queues, cancellation tests, missing verification-code failures, borrowed close docs, and Android retry helper visibility.

## Acceptance criteria

- [x] iOS progress queue tests prove every callback uses the configured queue.
- [x] Android cancellation test does not depend on real timing and releases injected OkHttp resources.
- [x] Missing verification-code tests assert the exact intended failure.
- [x] Borrowed close docs state dedicated upload-session behavior.
- [x] Android transient retry test helper is not part of the public API.

## Verification

- `swift test --package-path Packages/MavioNetwork`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`

## Blocked by

None - can start immediately.
