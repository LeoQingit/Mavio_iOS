Status: complete
Label: complete

## What to build

Strengthen CI/test guardrails reported by the ten-agent review: timeout redaction behavior, wrapper script validation, Android workflow permissions, fixture strict mode, and flaky timeout guards.

## Acceptance criteria

- [x] Timeout command rendering is behaviorally probed for secret redaction.
- [x] Gradle wrapper executable scripts are checksum-validated.
- [x] Android workflow uses `permissions: contents: read`.
- [x] Fixture mirror test fails under strict external fixture mode when canonical fixtures are unavailable.
- [x] New queue/cancellation tests fail promptly and avoid brittle short waits.

## Blocked by

None - can start immediately.

## Completion notes

- `validate-network-ci-config.rb` now behaviorally exercises timeout command rendering and fails if secret values leak.
- Android Gradle wrapper validation now checks executable wrapper scripts as well as wrapper jars/properties.
- Android network-unit workflow declares least-privilege read permissions and runs JVM tests with explicit fixture root plus strict external fixture mode.
- Fixture mirror tests now support strict external fixture mode and compare against the actual env/property/sibling fixture root resolved by `ContractFixtureLoader`, so Android standalone CI can use its checked-in fixture root without classpath fallback or sibling checkout assumptions.
- iOS progress queue waits were made less brittle, and Android cancellation tests now have local timeout guards.

## Verification

- `bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh && ruby Scripts/validate-network-ci-config.rb` passed.
- `Scripts/validate-gradle-wrapper.sh` passed.
- `ruby -e 'require "yaml"; YAML.load_file(".github/workflows/network-unit.yml"); puts "android workflow yaml ok"'` passed in the Android repo.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" MAVIO_NETWORK_CONTRACT_FIXTURES="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.networkContractFixtures="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" -Dmavio.requireExternalContractFixtures=true :mavio-network:test --tests 'com.mavio.network.ContractFixtureLoaderTest.strict external fixture mode fails instead of falling back to bundled fixtures' --tests 'com.mavio.network.ContractFixtureLoaderTest.bundled fixture mirror matches sibling fixture root when available' --rerun-tasks` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" MAVIO_NETWORK_CONTRACT_FIXTURES="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.networkContractFixtures="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" -Dmavio.requireExternalContractFixtures=true :mavio-network:check :mavio-app-networking:test` passed.
- CI/test-signal review initially found Android standalone CI did not activate strict fixture mode; the workflow now sets `MAVIO_NETWORK_CONTRACT_FIXTURES`, `MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1`, and matching Gradle system properties.
- CI/test-signal re-review then found the mirror test still assumed a sibling iOS checkout; the test now uses `ContractFixtureLoader.fixturesRoot()` so env/property roots are honored. Re-review passed with no remaining P1/P2 findings.
