Status: complete

## What to build

Resolve the actionable findings from the July 4 post-agent network review: clean-checkout submission boundary, Android proactive auth failure notification, iOS raw collector backend summary parity, diagnostic backend code redaction, fixture metadata assertions, and documentation/backlog cleanup.

## Acceptance criteria

- [x] Newly required source, fixture, script, and workflow files are accounted for in the submission boundary.
- [x] Android plain/custom proactive refresh failures notify according to the same failure policy as iOS.
- [x] iOS raw URLSession collection can recover bounded backend summary when `msg` is after the retained body cap.
- [x] Framework diagnostics do not log response-controlled backend code values.
- [x] Upload timeout fixture metadata is asserted by both platforms or removed.
- [x] API-decision findings are tracked separately rather than changed blindly.
- [x] iOS and Android verification commands pass.

## Blocked by

None - can start immediately.

## Verification

- iOS MavioNetwork package: `swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork` passed, 432 tests.
- iOS backend smoke tool: `swift test` in `Tools/MavioBackendSmoke` passed, 12 tests.
- Android network: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon :mavio-network:check` passed.
- Android strict fixture smoke: `MAVIO_NETWORK_CONTRACT_FIXTURES=... MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.networkContractFixtures=... -Dmavio.requireExternalContractFixtures=true :mavio-network:test --tests 'com.mavio.network.ContractFixtureLoaderTest.bundled fixture mirror matches sibling fixture root when available'` passed.
- iOS CI validator: `ruby Scripts/validate-network-ci-config.rb` passed.
- `git diff --check` passed across the touched iOS, MavioNetwork, Android, and mavio-network repositories.

## Current backlog references

- Android auth ownership remains tracked in `2026-07-04-android-auth-ownership-api-decision.md`.
- Android retained response body/public raw byte exposure remains tracked in `2026-07-04-android-retained-response-body-public-api.md`.
- Android response body copy ownership remains tracked in `2026-07-04-android-response-body-copy-ownership.md`.
- Cross-repo Android SHA pin governance remains tracked in `2026-07-04-source-controlled-android-sha-pin.md`.
- URL/host/path/baseURL defense items remain deferred by standing user decision and are not part of this issue.
