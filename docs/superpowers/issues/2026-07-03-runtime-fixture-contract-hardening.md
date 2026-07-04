Status: complete

## What to build

Strengthen shared runtime fixtures so they encode cross-platform behavior invariants rather than platform-specific smoke paths.

## Acceptance criteria

- [x] Upload progress fixture asserts monotonic non-terminal progress and final `1.0` only after success.
- [x] HTTP status fixture covers Mavio 401 unauthorized classification.
- [x] Timeout profile fixture names iOS and Android mechanisms explicitly.
- [x] iOS fixture tests exercise `NetworkClient.send`.
- [x] Timeout profile fixture documents that shared fixtures guard budgets/semantics while platform-local tests guard iOS dedicated-session routing and Android per-call timeout override branches.

## Verification

- `swift test --package-path Packages/MavioNetwork`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`

## Blocked by

None - can start immediately.
