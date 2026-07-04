# Android Gradle tests should receive strict fixture system property

Status: complete

## What to build

Android Gradle test workers should receive `mavio.requireExternalContractFixtures` whenever the root Gradle invocation sets it through a system property or Gradle property.

## Acceptance criteria

- [x] `tasks.test` forwards `mavio.requireExternalContractFixtures` into test workers.
- [x] Strict fixture mode can be invoked through `-Dmavio.requireExternalContractFixtures=true`.
- [x] Existing contract fixture tests still pass with fixtures present.

## Verification

- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.requireExternalContractFixtures=true :mavio-network:test --tests com.mavio.network.ContractFixtureLoaderTest`

## Blocked by

None - can start immediately.
