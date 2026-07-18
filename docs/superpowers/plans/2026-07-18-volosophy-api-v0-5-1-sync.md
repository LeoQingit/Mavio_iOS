# Volosophy API v0.5.1 Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move both clients to the live Volosophy hosts and make their public backend endpoint/model surfaces match OpenAPI `0.5.1`.

**Architecture:** Keep build-time environment selection unchanged and replace only the configured origins. Extend the existing hand-written `MavioAuthAPI`/`MavioUserAPI`/`MavioVerificationAPI` families symmetrically, using each platform's existing endpoint, query, upload, serializer, and response-decoder mechanisms.

**Tech Stack:** Swift 6/Foundation/XCTest, Kotlin/JVM/kotlinx.serialization/JUnit 5, local Markdown contracts.

## Global Constraints

- Production origin is exactly `https://api.volosophy.ai`; testing origin is exactly `https://testing.api.volosophy.ai` with no explicit port.
- OpenAPI source version is `0.5.1`; production and testing canonical JSON SHA-256 is `89ff6097296bcd9b548871e669d09f9be599781b21bb6c313df1cf25c47505d7`.
- Remove `/users/me/credits/today`; do not retain a callable deprecated endpoint.
- Avatar upload is authenticated `PUT /users/me/avatar`, raw bytes, `application/octet-stream`, and decodes `UserView`.
- Credit notice lookup is authenticated `GET /users/me/credits/notices` and may decode JSON `null`.
- Mark-read is authenticated `POST /users/me/credits/notices/read` with JSON `{ "id": String }` and an empty success response.
- Credit history accepts optional `last: String?` and `limit: Int?` query parameters and omits absent values.
- Credentials used to read Scalar documentation must never be committed, logged, or copied into tests/docs.
- Do not modify or stage pre-existing dirty issue/plan files.

---

### Task 1: iOS API contract

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`

**Interfaces:**
- Produces: `MavioUserAPI.listCredits(last:limit:)`, `uploadAvatar(_:)`, `creditNotice()`, `markCreditNoticeRead(id:)`, `CreditNoticeView`, `MarkCreditNoticeReadPayload`, and `UserView.avatar`.

- [x] **Step 1: Write failing endpoint/model tests**

Add tests that prepare each endpoint against `https://api.volosophy.test`, assert exact method/path/query/content type/auth policy, decode `null` notice and a populated notice, encode `{"id":"notice-id"}`, decode `avatar`, and assert the retired `credits/today` path is absent from production source.

- [x] **Step 2: Run the focused test and verify RED**

Run: `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests`

Expected: compilation/test failures because the new symbols and model properties do not exist and the retired path remains.

- [x] **Step 3: Implement the minimal iOS API surface**

Use `URLQueryItem` for `last`/`limit`, `.uploadData(data)` plus an explicit `Content-Type: application/octet-stream` header for avatar bytes, `.json()` for `UserView` and optional notice, and `.empty` for mark-read. Use `.refreshable`, `.noStore`, `.replaySafe`, and disabled transient retry for mutating endpoints, matching existing conservative endpoint policy.

- [x] **Step 4: Run the focused test and verify GREEN**

Run: `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests`

Expected: PASS.

### Task 2: Android API contract

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkDestination.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioApiModels.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`

**Interfaces:**
- Produces: `MavioUserApi.listCredits(last:limit:)`, `uploadAvatar(ByteArray)`, `creditNotice()`, `markCreditNoticeRead(id:)`, `CreditNoticeView`, `MarkCreditNoticeReadPayload`, and `UserView.avatar`.

- [x] **Step 1: Write failing endpoint/model tests**

Mirror the iOS assertions using `QueryItem`, `NetworkTask.UploadData`, `nullable` serializer support, and exact request bytes.

- [x] **Step 2: Run the focused test and verify RED**

Run: `./gradlew :mavio-network:test --tests com.mavio.network.MavioBackendApiTest --rerun-tasks`

Expected: compilation/test failures for missing symbols and the retained retired path.

- [x] **Step 3: Implement the minimal Android API surface**

Use optional `QueryItem` entries, `NetworkTask.UploadData`, explicit `Content-Type`, `CreditNoticeView.serializer().nullable`, and the same auth/replay/transport-retry semantics as iOS.

- [x] **Step 4: Run the focused test and verify GREEN**

Run: `./gradlew :mavio-network:test --tests com.mavio.network.MavioBackendApiTest --rerun-tasks`

Expected: PASS.

### Task 3: Live environment configuration and backend probes

**Files:**
- Modify: `Mavio/Networking/AppNetworkEnvironmentProvider.swift`
- Modify: `MavioTests/RealBackendConfigurationTests.swift`
- Modify: `MavioTests/RealBackendLifecycleTests.swift`
- Modify: `Scripts/run-real-backend-tests.sh`
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Scripts/validate-network-ci-config.rb`
- Modify: `Mavio/Info-Debug.plist`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkEnvironmentProvider.kt`
- Modify: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: Android real-backend configuration tests and validators that assert the retired default host.

**Interfaces:**
- Consumes: production/testing origins from Global Constraints.
- Produces: release/debug selection pointing to the live origins.

- [x] **Step 1: Change configuration expectations first and verify RED**

Update focused configuration assertions and lifecycle expectations to the new origins and absence of `listCreditsToday`, then run the platform-focused configuration tests. Expected: failures against old production values.

- [x] **Step 2: Update production configuration and lifecycle probes**

Replace only real configured/default origins; preserve `.test`, `.example.test`, MockWebServer routing, and URL-hardening test fixtures. Remove obsolete today-credit requests from lifecycle probes.

- [x] **Step 3: Verify GREEN**

Run iOS `RealBackendConfigurationTests` and Android `MavioAPIClientTest` plus real-backend reporter/configuration tests. Expected: PASS.

### Task 4: Contract documentation and full verification

**Files:**
- Modify: `docs/network-real-backend-testing.md`
- Modify: `docs/network-architecture.md` or the existing iOS network contract document containing environment origins
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: any generated/source contract validators that pin the above documentation text.

**Interfaces:**
- Consumes: all Task 1-3 behavior.
- Produces: human-readable OpenAPI `0.5.1` provenance and endpoint matrix.

- [x] **Step 1: Update docs and validator expectations**

Record both origins, OpenAPI version/hash, and the 15-path API surface; state that Scalar credentials are runtime-only secrets. Remove documentation of `credits/today`.

- [x] **Step 2: Run platform suites and gates**

Run focused package/module suites, source validators, and repository status checks. Expected: all commands exit 0 and no credential text appears under either repository.

- [x] **Step 3: Live contract probe**

Authenticate to each Scalar page using ephemeral shell variables, parse embedded OpenAPI JSON in memory or `/tmp`, and verify both canonical hashes remain equal to the accepted hash. Do not print or persist credentials.

- [x] **Step 4: Commit only task-owned files**

Commit the iOS package, Android network module/root, and iOS root in dependency order. Exclude every pre-existing dirty issue/plan file from staging.
