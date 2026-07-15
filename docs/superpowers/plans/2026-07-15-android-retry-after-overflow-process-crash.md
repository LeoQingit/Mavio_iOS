# Android 503 Retry-After Process-Crash Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development`.

**Goal:** Make OkHttp unable to parse or internally retry any 503
`Retry-After` response while preserving those headers for Mavio's bounded retry
policy.

**Architecture:** A network interceptor removes every `Retry-After` field from
a 503 response before OkHttp's follow-up interceptor sees it and stores the
ordered values under a private response-only marker. The outer application
interceptor removes that marker and restores the public fields after follow-up
processing. Incoming marker values are always discarded. This gives the Mavio
pipeline sole ownership of parsing and retry decisions without changing public
API or cross-platform policy.

**Tech Stack:** Kotlin/JVM, OkHttp 4.12, MockWebServer, coroutines-test, JUnit,
Gradle, JDK 17.

## Global constraints

- Production ownership is limited to
  `OkHttpNetworkTransport.kt`; test and gate ownership is limited to
  `OkHttpTransportTest.kt`, `build.gradle.kts`, and the existing Gradle smoke
  registry assertion if its expected map must change.
- Use the real default `OkHttpNetworkTransport` and real MockWebServer; a mocked
  interceptor chain cannot prove the dependency crash is contained.
- Preserve every ordered response-header value already accepted by OkHttp.
- Never trust a server-provided `X-Mavio-Original-Retry-After` value.
- Do not change 429 handling, framework retry policy, public API, or iOS code.

### Task 1: Prove the crash and define the transport contract

- [x] Replace the zero-only transport test with a table covering `0`, `1`,
  `2147483647`, `2147483648`, malformed text, and HTTP-date values.
- [x] Install and restore a bounded default uncaught-exception recorder around
  each real request. Before the production change, require the overflow row to
  fail because OkHttp reports `NumberFormatException` on its dispatcher thread.
- [x] Assert status 503, exact header values, body bytes, exactly one server
  request, and no uncaught exception for every row after the fix.
- [x] Add focused cases for ordered duplicate values, an injected private
  marker, and a non-503 control.
- [x] Register the primary regression identity in `requiredNetworkTests` and
  keep the smoke registry exact.

### Task 2: Contain Retry-After below OkHttp follow-up

- [x] Generalize the zero-only interceptors to all 503 `Retry-After` values.
- [x] At the network layer, remove both public and private marker fields, then
  add one private marker field per original public value.
- [x] At the outer layer, remove the private marker and restore one public field
  per preserved value. Responses without preserved values must not gain a
  public header.
- [x] Remove the obsolete integer parser so no dependency-containment decision
  depends on value syntax.
- [x] Run the RED test again and require GREEN without changing its assertions.

### Task 3: Verify, review, and integrate

- [x] Run the primary regression repeatedly, all focused controls, the complete
  `OkHttpTransportTest`, nested `test --rerun-tasks`, `requiredNetworkTests`, and
  `check` under JDK 17 with the standard deterministic Gradle settings.
- [x] Verify `git diff --check`, production scope, exact required-test registry,
  and a clean nested commit; commit the nested module.
- [x] Dispatch independent runtime and test-quality reviews. Resolve every
  confirmed finding and rerun affected tests.
- [x] Advance and commit only the Android parent gitlink.
- [x] Close the issue and this plan with RED/GREEN evidence, gate counts, review
  results, and commit SHAs without staging unrelated iOS closure documents.

## Completion evidence

- First RED: uncaught dispatcher `NumberFormatException` for decimal overflow.
- Review-driven RED: uncaught `IllegalArgumentException` while strictly moving
  a lenient obs-text response value.
- Final implementation treats parsed remote header values as opaque and moves
  them through `Headers.newBuilder()` plus `addUnsafeNonAscii` below and above
  OkHttp follow-up processing.
- Final gates: primary regression GREEN; transport 101/101; nested 677/677;
  required 74/74; `check` and `git diff --check` GREEN.
- Reviews: initial runtime review found one Important item; after correction,
  runtime and test-quality reviewers both returned `0/0/0`.
- Commits: nested `b21c236`; Android parent `16d4f84`.
