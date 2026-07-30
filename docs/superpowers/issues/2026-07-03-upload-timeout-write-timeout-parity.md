# Upload timeout write semantics should be fixed or documented

Status: complete

## What to build

Android upload timeout handling should be reviewed for parity with iOS request/resource timeout semantics. If OkHttp can apply per-upload write timeout without cloning broad client policy, implement it; otherwise document the remaining intentional semantic difference.

## Acceptance criteria

- [x] Android upload timeout path is checked for `writeTimeout` behavior, not only `callTimeout`.
- [x] The narrow implementation uses a derived OkHttp client per non-standard upload profile, preserving the original client policy while overriding upload `callTimeout` and `writeTimeout`.
- [x] Tests assert the write-timeout setting for upload profiles and shared fixtures record `androidWriteTimeoutSeconds`.

## Verification

- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.upload timeout profile overrides write timeout for upload calls' --tests 'com.mavio.network.OkHttpTransportTest.upload timeout profiles map to finite session configurations' --tests 'com.mavio.network.RuntimeContractFixtureTest.upload timeout profiles match shared fixtures'`
- `swift test --package-path Packages/MavioNetwork --filter RuntimeContractFixtureTests/testUploadTimeoutProfilesMatchSharedFixtures`

## Blocked by

None - completed with a narrow transport implementation.
