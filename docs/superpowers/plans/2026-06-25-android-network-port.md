# Android Network Framework Port Implementation Plan

> Initial Android port historical record. Do not execute as current backlog; the sibling Android repo now exists and has later parity, strict-review, and CI hardening history. Use Android source plus final verification issues as current truth.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a Kotlin/OkHttp Android-side port of the current iOS network framework in `/Users/leoqin/Developer/Mavio/mavio_android`, including core network semantics, Mavio backend SDK endpoints, app glue, GCS, and Gemini endpoint factories.

**Architecture:** Create an independent Gradle project with a pure Kotlin/JVM `:mavio-network` core module and a Kotlin/JVM `:mavio-app-networking` glue module. Keep all public production traffic behind `Endpoint` and `NetworkClient.send`, with OkHttp raw transport internal only. Implement behavior contract-first from the iOS tests and sources, preserving current iOS semantics for retry, decoder empty-body policy, header policy, auth replay, body limits, SSRF filtering, and logging redaction.

**Tech Stack:** Kotlin/JVM, Gradle Kotlin DSL, Kotlin coroutines, kotlinx.serialization, OkHttp, MockWebServer, JUnit 5.

---

## Current Context

- Android target directory: `/Users/leoqin/Developer/Mavio/mavio_android`
- Current Android directory state: empty, not a git repository
- Plan/spec source: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-06-25-android-network-port-design.md`
- iOS core source reference:
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/`
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/`
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/`
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Domain/`
- iOS test reference:
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/`
  - `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Local environment finding before this plan:
  - `java -version` fails because no Java runtime is installed.
  - `gradle -v` fails because Gradle is not installed.

## Cross-Phase Rules

- Do not modify the iOS network package while implementing this Android port.
- Do not expose public raw OkHttp request transport APIs.
- Keep `:mavio-network` free of Android framework dependencies.
- Preserve current iOS protocol-level header behavior. Do not add Android-only bans for `Content-Length`, `Transfer-Encoding`, `Connection`, `TE`, `Trailer`, `Upgrade`, `Expect`, or `Keep-Alive`.
- Preserve current iOS NET-1 and R3 behavior:
  - HTTP 429/503/`Retry-After` do not retry by default.
  - Empty response bodies are decoder-owned; JSON empty body fails and empty decoder accepts compatible empty bodies.
- Use TDD for every task: write failing tests first, run the focused test, implement, rerun focused test, then run the relevant module test.
- Commit after each task when tests pass.

## File Structure

Create these top-level Android files:

- `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`
- `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
- `/Users/leoqin/Developer/Mavio/mavio_android/gradle/wrapper/gradle-wrapper.properties`
- `/Users/leoqin/Developer/Mavio/mavio_android/gradlew`
- `/Users/leoqin/Developer/Mavio/mavio_android/gradlew.bat`
- `/Users/leoqin/Developer/Mavio/mavio_android/.gitignore`

Create the core module:

- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/support/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/`

Create the app glue module:

- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/domain/`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/`

---

## Task 0: Environment And Gradle Project Baseline

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/.gitignore`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/AppGlueSmokeTest.kt`

- [ ] **Step 1: Verify execution prerequisites**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
java -version
gradle -v
```

Expected before setup on the current machine:

```text
java -version: fails because no Java runtime is installed
gradle -v: command not found
```

Install JDK 17 and Gradle before creating the wrapper. On this Mac, use Homebrew if available:

```bash
brew install --cask temurin@17
brew install gradle
```

After installation, run:

```bash
/usr/libexec/java_home -V
java -version
gradle -v
```

Expected:

```text
java -version reports a 17.x runtime
gradle -v reports an installed Gradle runtime
```

- [ ] **Step 2: Create settings and root build files**

Create `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`:

```kotlin
pluginManagement {
    repositories {
        gradlePluginPortal()
        mavenCentral()
        google()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        mavenCentral()
        google()
    }
}

rootProject.name = "mavio-android"
include(":mavio-network")
include(":mavio-app-networking")
```

Create `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`:

```kotlin
plugins {
    kotlin("jvm") version "2.0.21" apply false
    kotlin("plugin.serialization") version "2.0.21" apply false
}

allprojects {
    group = "com.mavio"
    version = "0.1.0"
}
```

Create `/Users/leoqin/Developer/Mavio/mavio_android/.gitignore`:

```gitignore
.gradle/
build/
**/build/
.idea/
*.iml
local.properties
```

- [ ] **Step 3: Create module build files**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`:

```kotlin
plugins {
    kotlin("jvm")
    kotlin("plugin.serialization")
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    testImplementation(kotlin("test"))
    testImplementation("org.junit.jupiter:junit-jupiter:5.11.3")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
    testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
}

tasks.test {
    useJUnitPlatform()
}
```

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`:

```kotlin
plugins {
    kotlin("jvm")
    kotlin("plugin.serialization")
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation(project(":mavio-network"))
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")

    testImplementation(kotlin("test"))
    testImplementation("org.junit.jupiter:junit-jupiter:5.11.3")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
    testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
}

tasks.test {
    useJUnitPlatform()
}
```

- [ ] **Step 4: Write smoke tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt`:

```kotlin
package com.mavio.network

import kotlin.test.Test
import kotlin.test.assertEquals

class GradleSmokeTest {
    @Test
    fun `core module test runtime works`() {
        assertEquals(4, 2 + 2)
    }
}
```

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/AppGlueSmokeTest.kt`:

```kotlin
package com.mavio.app

import kotlin.test.Test
import kotlin.test.assertTrue

class AppGlueSmokeTest {
    @Test
    fun `app glue module test runtime works`() {
        assertTrue("mavio".startsWith("mav"))
    }
}
```

- [ ] **Step 5: Generate Gradle wrapper and run tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
gradle wrapper --gradle-version 8.10.2
./gradlew test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 6: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git init
git add .
git commit -m "chore: initialize android network project"
```

Expected:

```text
[main abc1234] chore: initialize android network project
```

---

## Task 1: Core Models, Decoders, Errors, And Mavio Backend SDK Endpoints

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/Endpoint.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkDestination.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkTask.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/RequestBody.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/ResponseDecoder.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/Http.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/support/NetworkEnvironment.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/support/DeviceInfoProvider.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioApiModels.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioAuthApi.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioVerificationApi.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`

- [ ] **Step 1: Write failing Mavio backend endpoint tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt` with these initial tests:

```kotlin
package com.mavio.network

import com.mavio.network.core.MavioAuthPolicy
import com.mavio.network.core.NetworkDestination
import com.mavio.network.mavio.AuthPayload
import com.mavio.network.mavio.CodePurpose
import com.mavio.network.mavio.MavioAuthApi
import com.mavio.network.mavio.MavioUserApi
import com.mavio.network.mavio.MavioVerificationApi
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class MavioBackendApiTest {
    private val json = Json { encodeDefaults = false; ignoreUnknownKeys = true }

    @Test
    fun `auth payload encodes documented external variant keys`() {
        val encoded = json.encodeToString<AuthPayload>(
            AuthPayload.EmailPassword(
                email = "user@example.com",
                passwordHash = "hash"
            )
        )

        assertEquals(
            """{"EmailPassword":{"email":"user@example.com","password_hash":"hash"}}""",
            encoded
        )
    }

    @Test
    fun `session endpoint factories use documented paths methods and auth policies`() {
        assertMavioEndpoint(MavioAuthApi.signIn(AuthPayload.EmailPassword("u@example.com", "hash")), "/sessions", "POST", MavioAuthPolicy.None)
        assertMavioEndpoint(MavioAuthApi.listSessions(), "/sessions", "GET", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioAuthApi.signOut(), "/sessions/current", "DELETE", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioAuthApi.refreshSession(), "/sessions/current/refresh", "POST", MavioAuthPolicy.NoRefresh)
        assertMavioEndpoint(MavioAuthApi.revokeSession("018f6f24-0000-7000-8000-000000000001"), "/sessions/018f6f24-0000-7000-8000-000000000001", "DELETE", MavioAuthPolicy.Refreshable)
    }

    @Test
    fun `user and verification endpoint factories use documented contracts`() {
        assertMavioEndpoint(MavioUserApi.me(), "/users/me", "GET", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioUserApi.updateProfile("new_name"), "/users/me", "PATCH", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioUserApi.deleteAccount(), "/users/me", "DELETE", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioUserApi.listCredits(), "/users/me/credits", "GET", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioUserApi.changeEmail("new@example.com", "123456"), "/users/me/email", "PUT", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioUserApi.bindEmail("new@example.com", "hash", "123456"), "/users/me/email/bind", "POST", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioUserApi.changePassword("old", "new"), "/users/me/password", "PUT", MavioAuthPolicy.Refreshable)
        assertMavioEndpoint(MavioVerificationApi.requestCode("user@example.com", CodePurpose.Register), "/verifications", "POST", MavioAuthPolicy.None)
    }

    private fun assertMavioEndpoint(endpoint: com.mavio.network.core.Endpoint<*>, path: String, method: String, auth: MavioAuthPolicy) {
        val destination = endpoint.destination
        assertTrue(destination is NetworkDestination.Mavio)
        assertEquals(path, destination.path.value)
        assertEquals(method, endpoint.method.value)
        assertEquals(auth, destination.auth)
        assertEquals(com.mavio.network.core.EndpointCachePolicy.NoStore, endpoint.cachePolicy)
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.MavioBackendApiTest
```

Expected: FAIL because the core API and Mavio backend SDK types do not exist yet.

- [ ] **Step 2: Implement minimal core model and Mavio backend SDK**

Implement these Kotlin types:

```kotlin
package com.mavio.network.core

data class Endpoint<T>(
    val destination: NetworkDestination,
    val method: HttpMethod = HttpMethod.Get,
    val headers: Map<String, String> = emptyMap(),
    val queryItems: List<QueryItem> = emptyList(),
    val task: NetworkTask = NetworkTask.Plain,
    val acceptableStatusCodes: AcceptableStatusCodes = AcceptableStatusCodes.Success,
    val responseDecoder: ResponseDecoder<T>,
    val responseBodyLimit: ResponseBodyLimit = ResponseBodyLimit.Default,
    val cachePolicy: EndpointCachePolicy = EndpointCachePolicy.SessionDefault,
    val replayPolicy: EndpointReplayPolicy = EndpointReplayPolicy.Automatic
)
```

```kotlin
package com.mavio.network.core

sealed class NetworkDestination {
    data class Mavio(val path: MavioPath, val auth: MavioAuthPolicy) : NetworkDestination()
    data class External(val destination: ExternalDestination) : NetworkDestination()
}

enum class MavioAuthPolicy { None, NoRefresh, Refreshable }

@JvmInline
value class MavioPath private constructor(val value: String) {
    companion object {
        fun dynamic(value: String): MavioPath {
            require(value.startsWith("/")) { "Mavio path must start with /." }
            return MavioPath(value)
        }

        fun static(value: String): MavioPath = MavioPath(value)
    }
}
```

```kotlin
package com.mavio.network.core

sealed class HttpMethod(val value: String) {
    data object Get : HttpMethod("GET")
    data object Post : HttpMethod("POST")
    data object Put : HttpMethod("PUT")
    data object Patch : HttpMethod("PATCH")
    data object Delete : HttpMethod("DELETE")
}
```

Implement `MavioApiModels.kt` using `@Serializable` models with `@SerialName` for snake_case and external variant keys. `AuthPayload` must encode as:

```json
{"EmailPassword":{"email":"user@example.com","password_hash":"hash"}}
```

Implement endpoint factories with exact paths and auth policies from the tests.

- [ ] **Step 3: Add response decoder tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.EmptyResponse
import com.mavio.network.core.HttpResponseMetadata
import com.mavio.network.core.NetworkError
import com.mavio.network.core.ResponseDecoder
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class ResponseDecoderTest {
    private val response = HttpResponseMetadata(statusCode = 200, headers = emptyMap())

    @Test
    fun `empty decoder accepts compatible empty bodies`() = runTest {
        ResponseDecoder.empty().decode(response, ByteArray(0))
        ResponseDecoder.empty().decode(response, "null".encodeToByteArray())
        ResponseDecoder.empty().decode(response, "{}".encodeToByteArray())
    }

    @Test
    fun `empty decoder rejects non empty semantic payload`() = runTest {
        assertFailsWith<NetworkError.InvalidResponse> {
            ResponseDecoder.empty().decode(response, """{"ok":true}""".encodeToByteArray())
        }
    }

    @Test
    fun `json decoder rejects empty body`() = runTest {
        val error = assertFailsWith<NetworkError.DecodingFailed> {
            ResponseDecoder.json(EmptyResponse.serializer()).decode(response, ByteArray(0))
        }
        assertTrue(error.cause != null)
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.ResponseDecoderTest
```

Expected: FAIL until `ResponseDecoder`, `EmptyResponse`, and `NetworkError` are implemented.

- [ ] **Step 4: Implement decoders and errors**

Implement:

```kotlin
package com.mavio.network.core

sealed class NetworkError(message: String? = null, cause: Throwable? = null) : Exception(message, cause) {
    data object InvalidUrl : NetworkError("Invalid URL.")
    data class InvalidRequest(val reason: String) : NetworkError(reason)
    data class RequestFailed(override val cause: Throwable) : NetworkError("Request failed.", cause)
    data object InvalidResponse : NetworkError("Invalid response.")
    data class HttpStatus(val statusCode: Int, val body: ByteArray) : NetworkError("HTTP status $statusCode.")
    data class Unauthorized(val body: ByteArray) : NetworkError("Unauthorized.")
    data class ResponseTooLarge(val byteCount: Int, val limit: Int) : NetworkError("Response body is too large.")
    data class DecodingFailed(override val cause: Throwable) : NetworkError("Decoding failed.", cause)
    data class FileNotFound(val path: String) : NetworkError(path)
}
```

Implement `ResponseDecoder.json`, `ResponseDecoder.rawData`, `ResponseDecoder.empty`, and `ResponseDecoder.custom`. JSON empty body must throw `NetworkError.DecodingFailed`.

- [ ] **Step 5: Run focused and module tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.MavioBackendApiTest --tests com.mavio.network.ResponseDecoderTest
./gradlew :mavio-network:test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 6: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-network
git commit -m "feat: add network core models and mavio endpoints"
```

---

## Task 2: Request Preparation, Header Contract, URL Safety, And Logging Redaction

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointRequestPreparer.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/PreparedRequest.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/support/PathSafety.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/ExternalDestination.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/support/NetworkLogging.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/EndpointPreparationTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ExternalDestinationTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt`

- [ ] **Step 1: Write failing header preparation tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/EndpointPreparationTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.Endpoint
import com.mavio.network.core.EndpointRequestPreparer
import com.mavio.network.core.HttpMethod
import com.mavio.network.core.MavioAuthPolicy
import com.mavio.network.core.MavioPath
import com.mavio.network.core.NetworkDestination
import com.mavio.network.core.ResponseDecoder
import com.mavio.network.support.NetworkEnvironment
import com.mavio.network.support.StaticDeviceInfoProvider
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class EndpointPreparationTest {
    @Test
    fun `mavio request injects latest app headers and filters managed and retired headers`() = runTest {
        val endpoint = Endpoint(
            destination = NetworkDestination.Mavio(MavioPath.dynamic("/users/me"), MavioAuthPolicy.Refreshable),
            method = HttpMethod.Get,
            headers = mapOf(
                "X-App-Code" to "caller",
                "X-Client-Time" to "retired",
                "Authorization" to "Bearer caller",
                "X-Custom" to "kept"
            ),
            responseDecoder = ResponseDecoder.rawData()
        )

        val prepared = preparer().prepare(endpoint, authorizationTokenOverride = "token")

        assertEquals("com.mavio.test", prepared.headers["X-App-Code"])
        assertEquals("1.0", prepared.headers["X-App-Version"])
        assertEquals("Android", prepared.headers["X-App-Platform"])
        assertEquals("35", prepared.headers["X-App-Platform-Version"])
        assertEquals("Bearer token", prepared.headers["Authorization"])
        assertEquals("kept", prepared.headers["X-Custom"])
        assertFalse(prepared.headers.containsKey("X-Client-Time"))
    }

    @Test
    fun `external request filters ambient auth cookie forwarded and cache headers`() = runTest {
        val destination = com.mavio.network.core.ExternalDestination.https(java.net.URI("https://uploads.example.com/raw"))
        val endpoint = Endpoint(
            destination = NetworkDestination.External(destination),
            headers = mapOf(
                "Authorization" to "Bearer token",
                "Cookie" to "session=value",
                "Forwarded" to "for=127.0.0.1",
                "X-Forwarded-Host" to "internal",
                "Cache-Control" to "no-store",
                "X-Goog-Api-Key" to "kept-api-key"
            ),
            responseDecoder = ResponseDecoder.rawData()
        )

        val prepared = preparer().prepare(endpoint)

        assertFalse(prepared.headers.containsKey("Authorization"))
        assertFalse(prepared.headers.containsKey("Cookie"))
        assertFalse(prepared.headers.containsKey("Forwarded"))
        assertFalse(prepared.headers.containsKey("X-Forwarded-Host"))
        assertFalse(prepared.headers.containsKey("Cache-Control"))
        assertEquals("kept-api-key", prepared.headers["X-Goog-Api-Key"])
    }

    private fun preparer() = EndpointRequestPreparer(
        environment = NetworkEnvironment(baseUrl = java.net.URI("https://api.mavio.test"), isDebug = false),
        deviceInfo = StaticDeviceInfoProvider(
            appCode = "com.mavio.test",
            appVersion = "1.0",
            appPlatform = "Android",
            appPlatformVersion = "35"
        )
    )
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.EndpointPreparationTest
```

Expected: FAIL because request preparation is not implemented.

- [ ] **Step 2: Implement request preparation and latest header contract**

Implement `EndpointRequestPreparer` with exact header sets from the iOS baseline:

```kotlin
private val mavioManagedHeaderNames = setOf(
    "authorization",
    "proxy-authorization",
    "cookie",
    "set-cookie",
    "host",
    "forwarded",
    "x-forwarded-for",
    "x-forwarded-host",
    "x-forwarded-proto",
    "cache-control",
    "pragma",
    "x-app-code",
    "x-app-version",
    "x-app-platform",
    "x-app-platform-version",
    "x-app-time"
)

private val retiredMavioClientHeaderNames = setOf(
    "x-client-time",
    "x-app-id",
    "x-os-name",
    "x-os-version",
    "x-device-model"
)

private val externalAmbientHeaderNames = setOf(
    "authorization",
    "proxy-authorization",
    "cookie",
    "set-cookie",
    "host",
    "forwarded",
    "x-forwarded-for",
    "x-forwarded-host",
    "x-forwarded-proto",
    "cache-control",
    "pragma"
)
```

Implement token header validation using the same field-name scalar set and field-value control-character rejection as iOS.

- [ ] **Step 3: Write failing SSRF and path safety tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ExternalDestinationTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.ExternalDestination
import com.mavio.network.core.NetworkError
import kotlin.test.Test
import kotlin.test.assertFailsWith

class ExternalDestinationTest {
    @Test
    fun `rejects unsafe IPv4 and localhost literal hosts`() {
        listOf(
            "https://localhost/upload",
            "https://127.0.0.1/upload",
            "https://10.0.0.1/upload",
            "https://172.16.0.1/upload",
            "https://192.168.0.1/upload",
            "https://0177.0.0.1/upload",
            "https://2130706433/upload"
        ).forEach { value ->
            assertFailsWith<NetworkError.InvalidUrl> {
                ExternalDestination.https(java.net.URI(value))
            }
        }
    }

    @Test
    fun `rejects unsafe IPv6 translation and tunnel literal hosts`() {
        listOf(
            "https://[::1]/upload",
            "https://[fe80::1]/upload",
            "https://[fc00::1]/upload",
            "https://[64:ff9b::7f00:1]/upload",
            "https://[64:ff9b:1::7f00:1]/upload",
            "https://[2001::1]/upload",
            "https://[2002:7f00:1::]/upload",
            "https://[::ffff:127.0.0.1]/upload"
        ).forEach { value ->
            assertFailsWith<NetworkError.InvalidUrl> {
                ExternalDestination.https(java.net.URI(value))
            }
        }
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.ExternalDestinationTest
```

Expected: FAIL until `ExternalDestination` and host safety are implemented.

- [ ] **Step 4: Implement ExternalDestination and PathSafety**

Port logic from these Swift files:

- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Support/PathSafety.swift`

Implementation requirements:

- reject non-HTTPS schemes
- reject user info, password, fragment, empty host
- reject unsafe host text and percent-encoded boundary pollution
- reject unsafe IPv4, suspicious IPv4 numeric forms, and unsafe IPv6 literal ranges
- reject NAT64, Teredo, 6to4, IPv4-mapped, and IPv4-compatible unsafe literal hosts
- support `ExternalDestination.https(uri, allowedHosts)` exact case-insensitive host pinning

- [ ] **Step 5: Write failing logging redaction tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.NetworkEventRecorder
import com.mavio.network.support.CapturingNetworkLogger
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class NetworkLoggingTest {
    @Test
    fun `request logging records structure without token body path query or api key values`() {
        val logger = CapturingNetworkLogger()
        val recorder = NetworkEventRecorder(logger)

        recorder.logRequest(
            method = "GET",
            url = java.net.URI("https://api.mavio.test/users/me?token=secret&x=1"),
            headers = mapOf("Authorization" to "Bearer secret-token", "x-goog-api-key" to "api-secret"),
            attempt = 1,
            requestId = "request-1"
        )

        val rendered = logger.events.joinToString("\n") { it.toString() }
        assertTrue(rendered.contains("sensitive_headers=<redacted>"))
        assertFalse(rendered.contains("secret-token"))
        assertFalse(rendered.contains("api-secret"))
        assertFalse(rendered.contains("token=secret"))
        assertFalse(rendered.contains("/users/me"))
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.NetworkLoggingTest
```

Expected: FAIL until structured logging exists.

- [ ] **Step 6: Implement structured logging**

Implement:

- `NetworkLogger`
- `NoopNetworkLogger`
- `NetworkObservationEvent`
- `URLObservation`
- `NetworkRequestObservation`
- `NetworkResponseObservation`
- `NetworkEventRecorder`
- `CapturingNetworkLogger` in test source

Do not log raw path, raw query, header values, token values, API key values, or bodies.

- [ ] **Step 7: Run focused and module tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.EndpointPreparationTest --tests com.mavio.network.ExternalDestinationTest --tests com.mavio.network.NetworkLoggingTest
./gradlew :mavio-network:test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 8: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-network
git commit -m "feat: add request preparation and security boundaries"
```

---

## Task 3: OkHttp Transport, Streaming Body Limits, Uploads, And Cancellation

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/NetworkTransport.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Write failing body limit and transport tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.PreparedRequest
import com.mavio.network.core.ResponseBodyLimit
import com.mavio.network.core.NetworkError
import com.mavio.network.session.OkHttpNetworkTransport
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class OkHttpTransportTest {
    @Test
    fun `response body larger than limit throws response too large`() = runTest {
        MockWebServer().use { server ->
            server.enqueue(MockResponse().setResponseCode(200).setBody("abcdef"))
            server.start()

            val transport = OkHttpNetworkTransport()
            val request = PreparedRequest.getForTest(server.url("/large").toUri(), ResponseBodyLimit.Bytes(3))

            val error = assertFailsWith<NetworkError.ResponseTooLarge> {
                transport.execute(request)
            }

            assertEquals(3, error.limit)
            assertTrue(error.byteCount > 3)
        }
    }

    @Test
    fun `upload data reports monotonic progress and sends body`() = runTest {
        MockWebServer().use { server ->
            server.enqueue(MockResponse().setResponseCode(200).setBody("{}"))
            server.start()

            val progress = mutableListOf<Double>()
            val transport = OkHttpNetworkTransport()
            val request = PreparedRequest.uploadDataForTest(
                uri = server.url("/upload").toUri(),
                bytes = "abc".encodeToByteArray(),
                responseBodyLimit = ResponseBodyLimit.Default
            )

            transport.execute(request) { progress.add(it) }

            assertEquals("abc", server.takeRequest().body.readUtf8())
            assertEquals(1.0, progress.last())
            assertTrue(progress.zipWithNext().all { (left, right) -> right >= left })
        }
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest
```

Expected: FAIL until transport and test builders exist.

- [ ] **Step 2: Implement internal transport and response collector**

Implement `NetworkTransport`:

```kotlin
package com.mavio.network.session

import com.mavio.network.core.CollectedHttpResponse
import com.mavio.network.core.PreparedRequest

internal fun interface NetworkTransport {
    suspend fun execute(
        request: PreparedRequest,
        progress: ((Double) -> Unit)? = null
    ): CollectedHttpResponse
}
```

Implement `OkHttpNetworkTransport` using `suspendCancellableCoroutine` or a coroutine-friendly call wrapper. On coroutine cancellation, cancel the active OkHttp call.

Implement `ResponseBodyCollector` to read from `ResponseBody.byteStream()` in chunks, update observed byte count, retain data up to the effective limit or diagnostic cap, and throw `NetworkError.ResponseTooLarge` when ordinary response bodies exceed the endpoint limit.

- [ ] **Step 3: Implement upload request bodies**

Implement:

- data upload request body
- file upload request body
- progress reporting as monotonic `Double`
- final `1.0` only on successful write completion
- no progress after cancellation

Keep file expected-size behavior aligned with current iOS: enforce expected size when supplied; do not add Android-only protocol header checks.

- [ ] **Step 4: Run focused and module tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest
./gradlew :mavio-network:test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 5: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-network
git commit -m "feat: add okhttp transport and body limits"
```

---

## Task 4: Network Pipeline, Transport Retry, Token Refresh Single-Flight, And 401 Replay

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointReplayRules.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointFailureClassifier.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] **Step 1: Write failing retry and 401 replay tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.Endpoint
import com.mavio.network.core.HttpMethod
import com.mavio.network.core.MavioAuthPolicy
import com.mavio.network.core.MavioPath
import com.mavio.network.core.NetworkClient
import com.mavio.network.core.NetworkDestination
import com.mavio.network.core.NetworkError
import com.mavio.network.core.ResponseDecoder
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

class NetworkPipelineTest {
    @Test
    fun `http 429 503 and retry-after do not retry by default`() = runTest {
        listOf(429, 503).forEach { status ->
            val session = ScriptedTransport(
                ScriptedResponse(status, ByteArray(0), mapOf("Retry-After" to "1")),
                ScriptedResponse(200, "must-not-retry".encodeToByteArray())
            )
            val client = TestClients.client(transport = session)
            val endpoint = Endpoint(
                destination = TestClients.external("https://uploads.example.com/raw"),
                method = HttpMethod.Get,
                responseDecoder = ResponseDecoder.rawData()
            )

            val error = assertFailsWith<NetworkError.HttpStatus> {
                client.send(endpoint)
            }

            assertEquals(status, error.statusCode)
            assertEquals(1, session.requestCount)
        }
    }

    @Test
    fun `auth replay does not consume transport retry budget`() = runTest {
        val authSession = RefreshingAuthSession(current = "old-token", refreshed = "new-token")
        val transport = ScriptedTransport(
            ScriptedResponse(401, ByteArray(0)),
            ScriptedFailure.TransientConnectionLost,
            ScriptedResponse(200, "ok".encodeToByteArray())
        )
        val client = TestClients.client(authSession = authSession, transport = transport)
        val endpoint = Endpoint(
            destination = NetworkDestination.Mavio(MavioPath.dynamic("/users/me"), MavioAuthPolicy.Refreshable),
            method = HttpMethod.Get,
            responseDecoder = ResponseDecoder.rawData()
        )

        val body = client.send(endpoint)

        assertEquals("ok", body.decodeToString())
        assertEquals(listOf("Bearer old-token", "Bearer new-token", "Bearer new-token"), transport.authorizationHeaders)
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest
```

Expected: FAIL until `NetworkClient`, scripted test transport, auth session, retry, and replay exist.

- [ ] **Step 2: Implement auth interfaces and coordinator**

Implement:

- `AuthTokenRefreshPolicy`
- `AuthSessionAccessToken`
- `AuthSessionAccessContext`
- `AuthSessionRefreshing`
- `AuthSessionAccessContextProvider`
- `AuthSessionCurrentAccessTokenProvider`
- `AuthSessionRefreshCallbacks`
- `AuthSessionRefreshResult`
- `CoordinatedAuthSession`
- `TokenRefreshCoordinator`

Single-flight requirements:

- concurrent refresh callers share one refresh flight
- canceling one waiter does not cancel the shared flight
- canceling all waiters before commit cancels the flight
- commit result broadcasts to waiters
- refresh failure notifies once

- [ ] **Step 3: Implement pipeline and retry policy**

Implement:

- request preparation call
- proactive refresh for Mavio `.Refreshable`
- send through internal `NetworkTransport`
- transport retry only for transient transport errors and replay-safe endpoint rules
- HTTP status failure classification
- 401 refresh replay
- auth replay count independent from transport retry count
- reset `transportAttempt` to `1` after auth replay
- cancellation propagation

Keep default HTTP status retry behavior unchanged: no retry on 429/503/`Retry-After`.

- [ ] **Step 4: Add single-flight tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt` with tests equivalent to:

- concurrent callers share one refresh flight
- coordinator retries three times and then fails
- same refresh flight reports failure once
- pre-cancelled refresh does not start provider refresh
- cancellation after commit point receives commit result or commit failure consistently

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: PASS after coordinator implementation.

- [ ] **Step 5: Run focused and module tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest --tests com.mavio.network.TokenRefreshCoordinatorTest
./gradlew :mavio-network:test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 6: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-network
git commit -m "feat: add network pipeline and auth replay"
```

---

## Task 5: App Glue, Placeholder Session Store, GCS, And Gemini Endpoints

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/domain/UserCore.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioApiClient.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppDeviceInfoProvider.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkEnvironmentProvider.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkLogger.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/UploadUrlValidator.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GcsEndpoints.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadEndpoints.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/AppNetworkWiringTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/GcsEndpointTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/GeminiUploadEndpointTest.kt`

- [ ] **Step 1: Write failing app auth/session tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/AppNetworkWiringTest.kt`:

```kotlin
package com.mavio.app

import com.mavio.app.domain.Token
import com.mavio.app.domain.UserCore
import com.mavio.app.networking.AppAuthSessionCoordinator
import com.mavio.network.mavio.JwtDetail
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import java.time.Instant

class AppNetworkWiringTest {
    @Test
    fun `token with unknown expiry is nearly expired`() = runTest {
        val token = Token(token = "jwt", expiresAt = null)
        assertTrue(token.nearlyExpired())
    }

    @Test
    fun `app auth coordinator stages and commits refreshed token`() = runTest {
        val userCore = UserCore()
        userCore.update(Token("old", Instant.now().minusSeconds(60)))
        val coordinator = AppAuthSessionCoordinator(userCore) {
            JwtDetail(token = "new", tokenType = "Bearer", expiresAtUnixSeconds = 1_770_000_000)
        }

        val accessToken = coordinator.accessToken(com.mavio.network.auth.AuthTokenRefreshPolicy.ReuseIfValid)

        assertEquals("new", accessToken.token)
        assertEquals("new", userCore.currentToken()?.token)
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-app-networking:test --tests com.mavio.app.AppNetworkWiringTest
```

Expected: FAIL until app glue exists.

- [ ] **Step 2: Implement placeholder domain and app auth coordinator**

Implement:

- `User`
- `Token`
- `UserCore`
- `AppAuthSessionCoordinator`
- `MavioApiClient`
- `AppDeviceInfoProvider`
- `AppNetworkEnvironmentProvider`
- `AppNetworkLogger`

`Token.nearlyExpired()` must return `true` when `expiresAt == null`.

`AppAuthSessionCoordinator` must stage loaded sessions by monotonically wrapping `ULong` or `Long` refresh IDs and cap staged sessions at 8.

Avoid a strong retain cycle between coordinator, refresh client, and current-token auth session. Use a nullable box or provider lambda for the refresh client.

- [ ] **Step 3: Write failing GCS tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/GcsEndpointTest.kt`:

```kotlin
package com.mavio.app

import com.mavio.app.requests.GcsEndpoints
import com.mavio.app.requests.GcsUploadRangeStatus
import com.mavio.network.core.NetworkDestination
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFails
import kotlin.test.assertTrue

class GcsEndpointTest {
    @Test
    fun `check upload range builds documented endpoint`() {
        val endpoint = GcsEndpoints.checkUploadRange(java.net.URI("https://storage.googleapis.com/bucket/object"), 42)
        val destination = endpoint.destination

        assertTrue(destination is NetworkDestination.External)
        assertEquals("PUT", endpoint.method.value)
        assertEquals("0", endpoint.headers["Content-Length"])
        assertEquals("bytes */42", endpoint.headers["Content-Range"])
    }

    @Test
    fun `check upload range rejects negative size`() {
        assertFails {
            GcsEndpoints.checkUploadRange(java.net.URI("https://storage.googleapis.com/bucket/object"), -1)
        }
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-app-networking:test --tests com.mavio.app.GcsEndpointTest
```

Expected: FAIL until GCS endpoints exist.

- [ ] **Step 4: Implement GCS endpoint and upload URL validator**

Port behavior from:

- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GCSRequests.swift`
- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/UploadURLValidator.swift`

Implement:

- `GcsEndpoints.checkUploadRange(uri, size)`
- `GcsUploadRangeStatus`
- `GcsCheckUploadRangeResponse`
- range parser requiring `bytes=0-<end>` with `end >= 0` and `end < size`
- allowed host `storage.googleapis.com`

- [ ] **Step 5: Write failing Gemini tests**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/GeminiUploadEndpointTest.kt`:

```kotlin
package com.mavio.app

import com.mavio.app.requests.GeminiUploadEndpoints
import com.mavio.network.core.MavioAuthPolicy
import com.mavio.network.core.MavioPath
import com.mavio.network.core.NetworkDestination
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFails
import kotlin.test.assertTrue

class GeminiUploadEndpointTest {
    @Test
    fun `direct init builds start headers and api key`() {
        val endpoint = GeminiUploadEndpoints.directInit(
            apiKey = "api-key",
            fileSize = 123,
            mimeType = "video/mp4",
            displayName = "clip"
        )

        assertEquals("resumable", endpoint.headers["X-Goog-Upload-Protocol"])
        assertEquals("start", endpoint.headers["X-Goog-Upload-Command"])
        assertEquals("123", endpoint.headers["X-Goog-Upload-Header-Content-Length"])
        assertEquals("video/mp4", endpoint.headers["X-Goog-Upload-Header-Content-Type"])
        assertEquals("application/json", endpoint.headers["Content-Type"])
        assertEquals("api-key", endpoint.headers["x-goog-api-key"])
    }

    @Test
    fun `forwarded init uses mavio destination without api key`() {
        val endpoint = GeminiUploadEndpoints.forwardedInit(
            path = MavioPath.dynamic("/gemini/uploads"),
            fileSize = 123,
            mimeType = "video/mp4",
            displayName = "clip",
            auth = MavioAuthPolicy.Refreshable
        )

        assertTrue(endpoint.destination is NetworkDestination.Mavio)
        assertEquals(null, endpoint.headers["x-goog-api-key"])
    }

    @Test
    fun `direct upload rejects polluted upload host`() {
        assertFails {
            GeminiUploadEndpoints.directFileUpload(
                uploadUrl = java.net.URI("https://evil.example/upload/session"),
                fileData = "abc".encodeToByteArray()
            )
        }
    }
}
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-app-networking:test --tests com.mavio.app.GeminiUploadEndpointTest
```

Expected: FAIL until Gemini endpoints exist.

- [ ] **Step 6: Implement Gemini endpoint factories**

Port behavior from:

- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GeminiUploadRequests.swift`

Implement:

- `GeminiUploadConfig.uploadBaseUrl`
- `GeminiUploadEndpoints.directInit`
- `GeminiUploadEndpoints.forwardedInit`
- `GeminiUploadEndpoints.directFileUpload(uploadUrl, fileData)`
- `GeminiUploadEndpoints.directFileUpload(uploadUrl, file)`
- `GeminiUploadInitRequestBody`
- `GeminiFileInfo`
- `GeminiUploadInitResponse`
- `GeminiFileUploadResponse`
- `GeminiFileUploadInfo`
- allowed host `generativelanguage.googleapis.com`
- upload header decoder requiring `x-goog-upload-url`

- [ ] **Step 7: Run focused and module tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-app-networking:test --tests com.mavio.app.AppNetworkWiringTest --tests com.mavio.app.GcsEndpointTest --tests com.mavio.app.GeminiUploadEndpointTest
./gradlew :mavio-app-networking:test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 8: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-app-networking
git commit -m "feat: add app network glue and upload endpoints"
```

---

## Task 6: Final Contract Expansion, Public API Audit, And Strict Review

**Files:**
- Modify: tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/`
- Modify: tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [ ] **Step 1: Expand contract test matrix from iOS**

Add missing Android tests corresponding to the current iOS test groups:

- `EndpointModelTests.swift`
- `EndpointPreparationTests.swift`
- `NetworkPipelineTests.swift`
- `EndpointAuthPolicyTests.swift`
- `TokenRefreshCoordinatorTests.swift`
- `NetworkErrorBackendTests.swift`
- `MavioBackendAPITests.swift`
- `NetworkWiringTests.swift`

For each Swift test group, add a Kotlin test file or add cases to an existing Kotlin test file. Use the same behavior names where practical, with Kotlin backtick test names.

- [ ] **Step 2: Add public API surface test**

Add a test that scans production Kotlin source and fails if these public raw transport shapes appear:

```kotlin
Regex("""public\s+(class|interface|fun)\s+.*Raw.*Transport""")
Regex("""public\s+fun\s+execute\s*\(\s*request\s*:""")
Regex("""public\s+fun\s+newCall\s*\(""")
```

The test must allow internal transport implementations under `com.mavio.network.session`.

- [ ] **Step 3: Add no Android framework dependency test**

Add a test that scans `mavio-network/src/main/kotlin` and fails if it imports Android framework packages:

```kotlin
listOf(
    "import android.",
    "import androidx.",
    "android.content.Context",
    "android.os.Build"
)
```

App glue may contain Android-adjacent naming but remains JVM in this first version.

- [ ] **Step 4: Write contract documentation**

Create `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`:

```markdown
# Android Network Contract

The Android network framework is a behavior port of the current iOS MavioNetwork package.

## Intentional Matches

- Mavio backend SDK endpoint paths, methods, auth policies, request bodies, and response decoders match iOS.
- Latest Mavio request headers use X-App-Code, X-App-Version, X-App-Platform, X-App-Platform-Version, and X-App-Time.
- Retired X-Client-Time, X-App-Id, X-OS-Name, X-OS-Version, and X-Device-Model headers are filtered on Mavio requests.
- HTTP 429, HTTP 503, and Retry-After do not retry by default.
- JSON empty body fails; empty decoder accepts compatible empty bodies.
- Protocol-level headers are not tightened beyond current iOS behavior.

## Intentional Platform Difference

- Android uses internal OkHttp transport instead of URLSession.
- Android does not expose a public raw request transport API.
```

- [ ] **Step 5: Run full verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew test
```

Expected:

```text
BUILD SUCCESSFUL
```

- [ ] **Step 6: Commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add .
git commit -m "test: complete android network contract coverage"
```

---

## Final Verification

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew test
git status --short
```

Expected:

```text
BUILD SUCCESSFUL
```

`git status --short` should be empty after all task commits.

## Plan Self-Review

- Spec coverage:
  - Project layout is covered by Task 0.
  - Core Kotlin API shape is covered by Task 1.
  - Latest `X-App-*` header contract and retired header filtering are covered by Task 2.
  - SSRF, path safety, and logging redaction are covered by Task 2.
  - OkHttp transport, body limit, upload progress, and cancellation are covered by Task 3.
  - Pipeline, retry, 401 replay, and auth single-flight are covered by Task 4.
  - App glue, GCS, and Gemini are covered by Task 5.
  - Final contract expansion and API audits are covered by Task 6.
- Placeholder scan:
  - No unresolved placeholder instructions are used.
- Type consistency:
  - Kotlin names are consistent across tasks: `NetworkClient`, `Endpoint`, `ResponseDecoder`, `NetworkDestination`, `MavioAuthPolicy`, `AppAuthSessionCoordinator`, `MavioApiClient`.
- Known execution prerequisite:
  - The current machine needs JDK 17 and Gradle installed before Phase 0 can pass.
