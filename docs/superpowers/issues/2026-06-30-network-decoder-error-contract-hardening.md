# Network Decoder Error Contract Hardening

Status: complete
Label: ready-for-agent

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, DEC-1 / ERR-1.

## What to build

Harden the shared decoder/error mapping contract around the currently accepted runtime behavior. The change must preserve existing iOS and Android production semantics:

- JSON response decoders do not gate on response `Content-Type`.
- JSON response decoders reject empty bodies, including empty `204` responses; endpoints expecting empty responses must use the empty decoder.
- Empty decoders accept empty, blank, `null`, and `{}` bodies.
- Oversized Mavio backend error responses retain bounded body bytes and extract bounded `code`/`msg` summary, while intentionally dropping `detail`.

This issue is contract, test, and documentation only. It must not change production decoder, response collection, retained body, backend error parsing, URL, host, path, baseURL, SSRF, auth, retry, upload, or logging behavior.

## Acceptance criteria

- [x] Shared `decoder-error-mapping.json` covers JSON decoding with non-JSON `Content-Type`.
- [x] Shared fixture covers empty `204` with JSON decoder mapping to `decodingFailed`.
- [x] Shared fixture covers oversized backend error summary with `detail` intentionally absent and body truncation metadata asserted.
- [x] iOS and Android fixture drivers assert the added behavior through the real endpoint pipeline.
- [x] Android network contract documentation states the decoder/error semantics explicitly.
- [x] No production source code changes are made.

## Completion notes

- Added shared decoder/error fixture cases for non-JSON content type, empty 204 JSON decode failure, and oversized backend summary retention.
- Updated iOS and Android fixture drivers to support optional headers, generated oversized backend bodies, and backend detail/body-retention assertions.
- Documented the accepted Android decoder/error semantics to match iOS.
- Preserved production source code; changes are limited to contract fixture, tests, docs, and this issue.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter DecoderErrorMappingContractFixtureTests` failed before driver support because the generated-body fixture had no literal `body`.
- RED: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*DecoderErrorMappingContractFixtureTest' --rerun-tasks` failed before driver support because the generated-body fixture had no literal `body`.
- PASS: `swift test --package-path Packages/MavioNetwork --filter DecoderErrorMappingContractFixtureTests`
- PASS: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*DecoderErrorMappingContractFixtureTest' --rerun-tasks`

## Blocked by

- None - can start immediately
