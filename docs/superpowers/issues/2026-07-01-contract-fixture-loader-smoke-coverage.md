# Contract Fixture Loader Smoke Coverage

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 multi-agent network runtime parity review.

## What to build

Harden iOS and Android contract fixture loader smoke tests so every shared fixture is covered with a minimum case count.

## Acceptance criteria

- [x] iOS loader smoke covers all eight shared fixture files.
- [x] iOS loader smoke asserts minimum case counts for all eight fixture files.
- [x] Android loader smoke covers all eight shared fixture files.
- [x] Android loader smoke asserts minimum case counts for all eight fixture files.
- [x] No production source files are changed.
- [x] Focused iOS and Android loader tests pass.

## Design

`docs/superpowers/specs/2026-07-01-contract-fixture-loader-smoke-coverage-design.md`

## Blocked by

None - can start immediately.

## Completion notes

- iOS loader smoke now checks all eight `ContractFixtureName` cases against explicit minimum case counts.
- Android loader smoke now includes the previously omitted retry-idempotency, retry-http-status, and decoder-error-mapping fixtures.
- No production/runtime files were changed.
- Cross-platform review approved the scoped test-only diff.

## Verification

- RED: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoaderTest'` failed when Android asserted eight covered fixtures while the smoke map still listed five.
- GREEN focused iOS: `swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoaderTests`
- GREEN focused Android: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoaderTest'`
- GREEN regression iOS: `swift test --package-path Packages/MavioNetwork`
- GREEN regression Android: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`
