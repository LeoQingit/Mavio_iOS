Status: complete

## What to build

Disable transient transport/http retry for endpoints carrying one-time codes, password hashes, invite codes, or account deletion while preserving existing 401 replay gates.

## Acceptance criteria

- [x] Sensitive write endpoint tests assert `transportRetryPolicy` is disabled.
- [x] Replay policy remains explicit where 401 refresh replay is required.
- [x] iOS and Android endpoint policies match.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.MavioBackendApiTest'`

## Blocked by

None - can start immediately.
