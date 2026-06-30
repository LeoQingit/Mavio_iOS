# Network Form Encoding Contract Fixtures

Status: complete
Label: ready-for-agent

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, FRM-1.

## What to build

Add shared form body encoding contract fixtures that lock the byte-level `application/x-www-form-urlencoded` request body emitted by iOS and Android. The current runtime behavior is intentionally preserved: form bodies use HTML form semantics where spaces encode as `+`, literal plus signs encode as `%2B`, and `*` remains unescaped. Query encoding remains a separate RFC 3986 unreserved-only contract.

This issue does not change URL, host, path, port, baseURL, SSRF, TLS, redirect, upload, auth, or production form encoder behavior.

## Acceptance criteria

- [x] Shared fixtures cover sorted fields, spaces, literal plus signs, ampersands, equals signs, Unicode text, empty values, and form/query delimiter-like characters.
- [x] iOS tests assert the exact UTF-8 request body emitted for every shared form fixture.
- [x] Android tests assert the exact UTF-8 request body emitted for every shared form fixture.
- [x] iOS and Android tests assert the expected form body bytes are equal across platforms and reject any `platformDifferenceReason`.
- [x] Contract fixture loader coverage includes the new form encoding fixture.
- [x] Android network contract documentation explicitly states form body encoding semantics separately from query encoding semantics.

## Blocked by

- None - can start immediately

## Verification

- `swift test --package-path Packages/MavioNetwork --filter FormEncodingContractFixtureTests`
- `swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoaderTests`
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*FormEncodingContractFixtureTest' --tests '*ContractFixtureLoaderTest'`

## Completion notes

- Added `NetworkContractFixtures/form-encoding.json` as the shared byte-level form body contract.
- Added iOS and Android contract tests that prepare real POST endpoints through each platform's public endpoint preparation path and compare emitted body bytes to the shared fixture.
- Added Android contract documentation distinguishing HTML form body encoding from endpoint query encoding.
- No production encoding behavior changed.
- No URL, host, path, baseURL, SSRF, TLS, redirect, upload, auth, or input-defense production code changed.
