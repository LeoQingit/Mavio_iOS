Status: complete

## What to build

Close Android Gradle/Kotlin/fixture-path reproducibility gaps found after the runtime fixture work.

## Acceptance criteria

- [x] Android parent and standalone network module resolve Kotlin/Gradle consistently.
- [x] Shared fixture path is passed through daemon-stable Gradle properties.
- [x] JDK >=17 discovery behaves consistently across network scripts.
- [x] Android fixture loader has a strict external-fixture mode for integration gates, while standalone bundled fallback remains explicit.
- [x] Gradle wrapper validation fails closed on wrapper jar checksum, distribution URL, and distribution SHA pin drift.

## Verification

- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh`
- `diff -qr /Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.ContractFixtureLoaderTest' --tests 'com.mavio.network.RuntimeContractFixtureTest' --rerun-tasks`

## Blocked by

None - can start immediately.
