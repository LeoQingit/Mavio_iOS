# Cross-Platform Real Backend Network Testing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add Android JVM and Android instrumentation real-backend lifecycle coverage, then run iOS and Android real-backend tests from one synchronized runner.

**Architecture:** Keep `:mavio-network` pure Kotlin/JVM. Add a small Android test host for device-level instrumentation and a Kotlin/JVM real-backend test-support module so Android JVM and instrumentation tests execute the same lifecycle logic. Keep iOS real-backend tests as-is and wrap them from a cross-platform runner with explicit simulator/emulator governance and toolchain diagnostics.

**Tech Stack:** Swift/XCTest/SPM, Bash, Kotlin/JVM, Gradle Kotlin DSL, Kotlin coroutines, JUnit 5, Android Gradle Plugin, AndroidX Test, OkHttp-backed `MavioNetwork`.

---

## File Structure

### iOS repository

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
  - New synchronized runner for iOS CLI, Android JVM smoke, iOS App XCTest, and Android instrumentation.
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-real-backend-testing.md`
  - Operator guide for running and interpreting the cross-platform real-backend tests.
- Keep unchanged: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
  - Existing iOS Simulator/XCTest runner remains the iOS device gate.
- Keep unchanged: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke`
  - Existing iOS CLI smoke remains the iOS control group.

### Android repository

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`
  - Include new test-support and Android test-host modules.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
  - Add Android Gradle Plugin and Kotlin Android plugin declarations.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/build.gradle.kts`
  - Kotlin/JVM support module shared by Android JVM and instrumentation tests.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
  - Disposable-account generation, mutable auth session, lifecycle runner, and diagnostics.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt`
  - Opt-in Android JVM real-backend smoke test.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
  - Add test dependency on the shared test-support module.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
  - Add a minimal public testing client factory so the Android instrumentation host can exercise app wiring without making the core network module Android-aware.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`
  - Minimal Android application host for instrumentation tests.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/AndroidManifest.xml`
  - Minimal manifest for the test host.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/kotlin/com/mavio/androidtest/MainActivity.kt`
  - Empty activity only for test-host package install compatibility.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/res/values/styles.xml`
  - Minimal theme used by the empty test-host activity.
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`
  - Opt-in Android emulator/device real-backend lifecycle test.

## Task 1: Android Shared Real-Backend Lifecycle Support

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`

- [ ] **Step 1: Register the shared support module**

Modify `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts` so the module list contains this exact additional include:

```kotlin
include(":mavio-real-backend-test-support")
```

Keep the existing `:mavio-network` and `:mavio-app-networking` includes.

- [ ] **Step 2: Add the support module Gradle file**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/build.gradle.kts`:

```kotlin
plugins {
    kotlin("jvm")
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation(project(":mavio-network"))
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.9.0")
}
```

- [ ] **Step 3: Add the lifecycle support code**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`:

```kotlin
package com.mavio.testsupport

import com.mavio.network.auth.AuthSessionAccessContext
import com.mavio.network.auth.AuthSessionAccessToken
import com.mavio.network.auth.AuthSessionCurrentAccessTokenProvider
import com.mavio.network.auth.AuthTokenRefreshPolicy
import com.mavio.network.core.NetworkClient
import com.mavio.network.core.NetworkError
import com.mavio.network.mavio.AuthPayload
import com.mavio.network.mavio.CodePurpose
import com.mavio.network.mavio.JwtDetail
import com.mavio.network.mavio.MavioAuthApi
import com.mavio.network.mavio.MavioUserApi
import com.mavio.network.mavio.MavioVerificationApi
import com.mavio.network.mavio.UserView
import java.security.MessageDigest
import java.time.Instant
import java.util.UUID

data class RealBackendConfiguration(
    val baseUrl: String,
    val verificationCode: String
) {
    companion object {
        fun fromEnvironment(environment: Map<String, String> = System.getenv()): RealBackendConfiguration {
            return RealBackendConfiguration(
                baseUrl = environment["MAVIO_TEST_BASE_URL"]
                    ?: environment["MAVIO_REAL_BACKEND_BASE_URL"]
                    ?: "http://testing.api.mavio.ai:9000",
                verificationCode = environment["MAVIO_TEST_VERIFICATION_CODE"] ?: "037941"
            )
        }
    }
}

data class DisposableRealBackendAccount(
    val email: String,
    val passwordHash: String,
    val updatedPasswordHash: String,
    val username: String,
    val updatedUsername: String
) {
    companion object {
        fun make(prefix: String = "mavio-android-realbackend"): DisposableRealBackendAccount {
            val timestamp = Instant.now().epochSecond
            val uuidPrefix = UUID.randomUUID().toString().replace("-", "").lowercase().take(8)
            val usernameSuffix = timestamp.toString().takeLast(6) + uuidPrefix
            return DisposableRealBackendAccount(
                email = "$prefix+$timestamp-$uuidPrefix@example.com",
                passwordHash = sha256Hex("$prefix-password-$timestamp-$uuidPrefix"),
                updatedPasswordHash = sha256Hex("$prefix-updated-password-$timestamp-$uuidPrefix"),
                username = "rb$usernameSuffix",
                updatedUsername = "rb2$usernameSuffix"
            )
        }

        private fun sha256Hex(value: String): String {
            val digest = MessageDigest.getInstance("SHA-256").digest(value.toByteArray())
            return digest.joinToString("") { "%02x".format(it) }
        }
    }
}

class MutableBearerAuthSession : AuthSessionCurrentAccessTokenProvider {
    private var token: String? = null

    fun update(token: String) {
        this.token = token
    }

    override suspend fun accessToken(policy: AuthTokenRefreshPolicy): AuthSessionAccessToken {
        return currentAccessTokenContext().token
    }

    override suspend fun currentAccessTokenContext(): AuthSessionAccessContext {
        val value = token
        if (value.isNullOrEmpty()) {
            throw NetworkError.InvalidRequest("Real backend test access token is missing.")
        }
        return AuthSessionAccessContext(AuthSessionAccessToken.Current(value), failureReportGate = null)
    }

    override suspend fun handleRefreshFailure() = Unit
}

interface RealBackendStepReporter {
    fun started(index: Int, total: Int, label: String, account: DisposableRealBackendAccount)
    fun succeeded(index: Int, total: Int, label: String)
}

object StdoutRealBackendStepReporter : RealBackendStepReporter {
    override fun started(index: Int, total: Int, label: String, account: DisposableRealBackendAccount) {
        print("[$index/$total] $label email=${account.email} ...")
    }

    override fun succeeded(index: Int, total: Int, label: String) {
        println(" ok")
    }
}

class RealBackendLifecycleRunner(
    private val configuration: RealBackendConfiguration,
    private val account: DisposableRealBackendAccount,
    private val authSession: MutableBearerAuthSession,
    private val client: NetworkClient,
    private val reporter: RealBackendStepReporter = StdoutRealBackendStepReporter
) {
    private var cleanupToken: String? = null
    private var verifiedDisposableAccount = false
    private var lastStep = "initializing"

    suspend fun run() {
        try {
            runLifecycle()
        } catch (error: Throwable) {
            cleanupAfterFailure()
            throw RealBackendLifecycleFailure(lastStep, account, error)
        }
    }

    private suspend fun runLifecycle() {
        step(1, "request register code") {
            client.send(MavioVerificationApi.requestCode(account.email, CodePurpose.Register))
        }

        val registered = step(2, "register disposable account") {
            client.send(
                MavioAuthApi.signIn(
                    AuthPayload.EmailRegister(
                        email = account.email,
                        passwordHash = account.passwordHash,
                        code = configuration.verificationCode,
                        username = account.username
                    )
                )
            )
        }
        validateBearerToken(registered)
        cleanupToken = registered.token
        authSession.update(registered.token)

        val profile = step(3, "fetch current user") {
            client.send(MavioUserApi.me())
        }
        verifyDisposableAccountIdentity(profile, account.email, account.username)
        if (!profile.hasPassword) {
            throw RealBackendLifecycleError("Registered profile has_password was false.")
        }
        verifiedDisposableAccount = true
        val userId = profile.id

        val refreshed = step(4, "refresh session") {
            client.send(MavioAuthApi.refreshSession())
        }
        validateBearerToken(refreshed)
        cleanupToken = refreshed.token
        authSession.update(refreshed.token)

        val refreshedProfile = step(5, "fetch user with refreshed token") {
            client.send(MavioUserApi.me())
        }
        if (refreshedProfile.id != userId) {
            throw RealBackendLifecycleError("User id changed after refresh. expected=$userId actual=${refreshedProfile.id}")
        }

        step(6, "list sessions") {
            val sessions = client.send(MavioAuthApi.listSessions())
            if (sessions.none { it.current }) {
                throw RealBackendLifecycleError("No current session was returned.")
            }
        }

        step(7, "list credits") {
            client.send(MavioUserApi.listCredits())
        }

        val updatedProfile = step(8, "update username") {
            client.send(MavioUserApi.updateProfile(account.updatedUsername))
        }
        verifyDisposableAccountIdentity(updatedProfile, account.email, account.updatedUsername)

        val tokenBeforePasswordChange = cleanupToken
        step(9, "change password") {
            client.send(MavioUserApi.changePassword(account.passwordHash, account.updatedPasswordHash))
        }

        step(10, "verify old token unauthorized") {
            val oldToken = tokenBeforePasswordChange
                ?: throw RealBackendLifecycleError("Missing token from before password change.")
            authSession.update(oldToken)
            try {
                client.send(MavioUserApi.me())
                throw RealBackendLifecycleError("Old token remained authorized after password change.")
            } catch (error: Throwable) {
                if (error is RealBackendLifecycleError) throw error
                if (!isUnauthorized(error)) throw error
            }
        }

        val passwordSignIn = step(11, "login with new password") {
            client.send(
                MavioAuthApi.signIn(
                    AuthPayload.EmailPassword(
                        email = account.email,
                        passwordHash = account.updatedPasswordHash
                    )
                )
            )
        }
        validateBearerToken(passwordSignIn)
        cleanupToken = passwordSignIn.token
        authSession.update(passwordSignIn.token)

        val deletedToken = passwordSignIn.token
        step(12, "delete account") {
            deleteVerifiedDisposableAccount(account.updatedUsername)
            cleanupToken = null
            verifiedDisposableAccount = false
        }

        step(13, "deleted token unauthorized") {
            authSession.update(deletedToken)
            try {
                client.send(MavioUserApi.me())
                throw RealBackendLifecycleError("Deleted token remained authorized.")
            } catch (error: Throwable) {
                if (error is RealBackendLifecycleError) throw error
                if (!isUnauthorized(error)) throw error
            }
        }

        step(14, "lifecycle complete") {
            Unit
        }
    }

    private suspend fun cleanupAfterFailure() {
        if (!verifiedDisposableAccount) return
        val token = cleanupToken ?: return
        runCatching {
            authSession.update(token)
            deleteVerifiedDisposableAccount(account.username, account.updatedUsername)
        }
    }

    private suspend fun deleteVerifiedDisposableAccount(vararg acceptedUsernames: String) {
        val profile = client.send(MavioUserApi.me())
        verifyDisposableAccountIdentity(profile, account.email, *acceptedUsernames)
        client.send(MavioUserApi.deleteAccount())
    }

    private suspend fun <T> step(index: Int, label: String, operation: suspend () -> T): T {
        lastStep = label
        reporter.started(index, 14, label, account)
        val value = operation()
        reporter.succeeded(index, 14, label)
        return value
    }

    private fun validateBearerToken(detail: JwtDetail) {
        if (detail.token.isBlank()) {
            throw RealBackendLifecycleError("JWT token was empty.")
        }
        if (!detail.tokenType.equals("Bearer", ignoreCase = true)) {
            throw RealBackendLifecycleError("JWT token_type was ${detail.tokenType}.")
        }
        if (detail.expiresAtUnixSeconds <= Instant.now().epochSecond) {
            throw RealBackendLifecycleError("JWT expires_at was not in the future.")
        }
    }

    private fun verifyDisposableAccountIdentity(profile: UserView, email: String, vararg acceptedUsernames: String) {
        if (profile.email != email) {
            throw RealBackendLifecycleError("Profile email mismatch. expected=$email actual=${profile.email}")
        }
        if (profile.username !in acceptedUsernames) {
            throw RealBackendLifecycleError(
                "Profile username mismatch. expected=${acceptedUsernames.joinToString()} actual=${profile.username}"
            )
        }
        if (profile.id.isBlank()) {
            throw RealBackendLifecycleError("Profile id was empty.")
        }
    }

    private fun isUnauthorized(error: Throwable): Boolean {
        return error is NetworkError.Unauthorized
    }
}

class RealBackendLifecycleError(message: String) : RuntimeException(message)

class RealBackendLifecycleFailure(
    step: String,
    account: DisposableRealBackendAccount,
    underlying: Throwable
) : RuntimeException(
    "Real backend lifecycle failed at step '$step' for email=${account.email}: ${underlying.message}",
    underlying
)
```

- [ ] **Step 4: Verify the support module compiles**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-real-backend-test-support:build
```

Expected with JDK 17 configured: `BUILD SUCCESSFUL`.

If the current shell still reports `Unable to locate a Java Runtime`, stop this task and record that JDK 17 must be installed or `JAVA_HOME` must be exported before Android implementation can be verified.

- [ ] **Step 5: Commit Task 1**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git add settings.gradle.kts mavio-real-backend-test-support
git commit -m "test: add android real backend lifecycle support"
```

## Task 2: Android JVM Real-Backend Smoke Test

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt`

- [ ] **Step 1: Add the support module as a test dependency**

Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts` so the `dependencies` block includes:

```kotlin
testImplementation(project(":mavio-real-backend-test-support"))
```

- [ ] **Step 2: Add the opt-in JVM smoke test**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt`:

```kotlin
package com.mavio.network

import com.mavio.network.core.NetworkClient
import com.mavio.network.support.DeviceInfoProvider
import com.mavio.network.support.NetworkEnvironment
import com.mavio.network.support.NoopNetworkLogger
import com.mavio.testsupport.DisposableRealBackendAccount
import com.mavio.testsupport.MutableBearerAuthSession
import com.mavio.testsupport.RealBackendConfiguration
import com.mavio.testsupport.RealBackendLifecycleRunner
import java.net.URI
import kotlin.test.Test
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assumptions.assumeTrue

class RealBackendLifecycleSmokeTest {
    @Test
    fun `real backend disposable account lifecycle`() = runTest {
        assumeTrue(
            System.getenv("MAVIO_RUN_REAL_BACKEND_TESTS") == "1",
            "Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run Android real backend lifecycle smoke."
        )

        val configuration = RealBackendConfiguration.fromEnvironment()
        val account = DisposableRealBackendAccount.make()
        val authSession = MutableBearerAuthSession()
        val client = NetworkClient(
            environment = NetworkEnvironment(URI(configuration.baseUrl), isDebug = true),
            authSession = authSession,
            deviceInfo = object : DeviceInfoProvider {
                override val appCode = "mavio-android-jvm-real-backend-tests"
                override val appVersion = "1.0"
                override val appPlatform = "Android-JVM"
                override val appPlatformVersion = System.getProperty("java.version")
            },
            logger = NoopNetworkLogger()
        )

        try {
            RealBackendLifecycleRunner(
                configuration = configuration,
                account = account,
                authSession = authSession,
                client = client
            ).run()
        } finally {
            client.close()
        }
    }
}
```

- [ ] **Step 3: Verify the test skips by default**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest
```

Expected with JDK 17 configured: `BUILD SUCCESSFUL`, with the test reported as skipped or aborted by JUnit assumptions.

- [ ] **Step 4: Verify the real backend smoke path**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
MAVIO_RUN_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest
```

Expected: `BUILD SUCCESSFUL` and progress output reaching `[14/14] lifecycle complete ... ok`.

- [ ] **Step 5: Commit Task 2**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git add mavio-network/build.gradle.kts mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt
git commit -m "test: add android jvm real backend smoke"
```

## Task 3: Android App-Wiring Testing Factory

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] **Step 1: Add a failing unit test for the testing factory**

Append this test to `MavioAPIClientTest`:

```kotlin
@Test
fun `testing client factory builds debug client with supplied auth session`() {
    val auth = RecordingAuthSession("factory-token")
    val client = MavioAPIClient.makeTestingClient(
        baseUrl = URI("http://testing.api.mavio.ai:9000"),
        authSession = auth,
        appCode = "com.mavio.instrumented.test",
        appVersion = "1.0",
        appPlatformVersion = "AndroidTest"
    )

    try {
        assertIs<NetworkClient>(client)
    } finally {
        client.close()
    }
}
```

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.MavioAPIClientTest
```

Expected before implementation: Kotlin compilation fails because `makeTestingClient` does not exist.

- [ ] **Step 2: Add the testing factory**

In `MavioAPIClient.kt`, add this public function inside `object MavioAPIClient`:

```kotlin
fun makeTestingClient(
    baseUrl: java.net.URI,
    authSession: AuthSessionRefreshing,
    appCode: String,
    appVersion: String,
    appPlatform: String = "Android",
    appPlatformVersion: String
): NetworkClient {
    return makeClient(
        Dependencies.static(
            appCode = appCode,
            appVersion = appVersion,
            appPlatform = appPlatform,
            appPlatformVersion = appPlatformVersion,
            environmentProvider = AppNetworkEnvironmentProvider(
                NetworkEnvironment(baseUrl = baseUrl, isDebug = true)
            ),
            logger = NoopNetworkLogger(),
            authSession = authSession
        )
    )
}
```

Use fully-qualified `java.net.URI` if the file does not already import `URI`. `NetworkEnvironment`, `NoopNetworkLogger`, `AuthSessionRefreshing`, and `NetworkClient` are already imported in this file.

- [ ] **Step 3: Verify the unit test passes**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.MavioAPIClientTest
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 4: Run app-networking tests**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-app-networking:test
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 5: Commit Task 3**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git add mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt \
        mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt
git commit -m "test: expose android app testing client factory"
```

## Task 4: Android Instrumentation Test Host

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/AndroidManifest.xml`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/kotlin/com/mavio/androidtest/MainActivity.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/res/values/styles.xml`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`

- [ ] **Step 1: Add Android plugin declarations**

Modify `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`:

```kotlin
plugins {
    kotlin("jvm") version "2.0.21" apply false
    kotlin("plugin.serialization") version "2.0.21" apply false
    kotlin("android") version "2.0.21" apply false
    id("com.android.application") version "8.7.3" apply false
}

allprojects {
    group = "com.mavio"
    version = "0.1.0"
}
```

- [ ] **Step 2: Register the Android test host module**

Modify `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts` so it includes:

```kotlin
include(":mavio-android-test-host")
```

- [ ] **Step 3: Add the test host Gradle file**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`:

```kotlin
plugins {
    id("com.android.application")
    kotlin("android")
}

android {
    namespace = "com.mavio.androidtest"
    compileSdk = 36
    compileSdkExtension = 20

    defaultConfig {
        applicationId = "com.mavio.androidtest"
        minSdk = 26
        targetSdk = 36
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        testInstrumentationRunnerArguments["mavioRunRealBackendTests"] =
            providers.environmentVariable("MAVIO_RUN_REAL_BACKEND_TESTS").orElse("").get()
        testInstrumentationRunnerArguments["mavioTestBaseUrl"] =
            providers.environmentVariable("MAVIO_TEST_BASE_URL").orElse("http://testing.api.mavio.ai:9000").get()
        testInstrumentationRunnerArguments["mavioVerificationCode"] =
            providers.environmentVariable("MAVIO_TEST_VERIFICATION_CODE").orElse("037941").get()
    }
}

dependencies {
    implementation(project(":mavio-app-networking"))

    androidTestImplementation(project(":mavio-real-backend-test-support"))
    androidTestImplementation("androidx.test:core:1.6.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
}
```

- [ ] **Step 4: Add the manifest and empty activity**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/AndroidManifest.xml`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />

    <application
        android:allowBackup="false"
        android:label="Mavio Network Test Host"
        android:supportsRtl="true"
        android:theme="@style/AppTheme">
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
```

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/res/values/styles.xml`:

```xml
<resources>
    <style name="AppTheme" parent="android:style/Theme.Material.Light.NoActionBar" />
</resources>
```

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/main/kotlin/com/mavio/androidtest/MainActivity.kt`:

```kotlin
package com.mavio.androidtest

import android.app.Activity

class MainActivity : Activity()
```

- [ ] **Step 5: Add the instrumentation test**

Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`:

```kotlin
package com.mavio.androidtest

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.mavio.app.networking.MavioAPIClient
import com.mavio.testsupport.DisposableRealBackendAccount
import com.mavio.testsupport.MutableBearerAuthSession
import com.mavio.testsupport.RealBackendConfiguration
import com.mavio.testsupport.RealBackendLifecycleRunner
import java.net.URI
import kotlinx.coroutines.test.runTest
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class RealBackendInstrumentedTest {
    @Test
    fun realBackendDisposableAccountLifecycle() = runTest {
        val arguments = InstrumentationRegistry.getArguments()
        assumeTrue(
            "Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run Android instrumentation real backend lifecycle.",
            arguments.getString("mavioRunRealBackendTests") == "1"
        )

        val configuration = RealBackendConfiguration(
            baseUrl = arguments.getString("mavioTestBaseUrl") ?: "http://testing.api.mavio.ai:9000",
            verificationCode = arguments.getString("mavioVerificationCode") ?: "037941"
        )
        val account = DisposableRealBackendAccount.make(prefix = "mavio-android-instrumented")
        val authSession = MutableBearerAuthSession()
        val client = MavioAPIClient.makeTestingClient(
            baseUrl = URI(configuration.baseUrl),
            authSession = authSession,
            appCode = "mavio-android-instrumented-tests",
            appVersion = "1.0",
            appPlatform = "Android",
            appPlatformVersion = android.os.Build.VERSION.RELEASE ?: "AndroidTest"
        )

        try {
            RealBackendLifecycleRunner(
                configuration = configuration,
                account = account,
                authSession = authSession,
                client = client
            ).run()
        } finally {
            client.close()
        }
    }
}
```

- [ ] **Step 6: Verify host builds**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-android-test-host:assembleDebug :mavio-android-test-host:assembleDebugAndroidTest
```

Expected with JDK 17 and installed Android SDK: `BUILD SUCCESSFUL`.

- [ ] **Step 7: Verify instrumentation skips by default**

Run from `/Users/leoqin/Developer/Mavio/mavio_android` with a booted emulator/device:

```bash
./gradlew :mavio-android-test-host:connectedDebugAndroidTest
```

Expected: `BUILD SUCCESSFUL`, with `RealBackendInstrumentedTest` skipped by assumption.

- [ ] **Step 8: Verify real backend instrumentation**

Run from `/Users/leoqin/Developer/Mavio/mavio_android` with a booted emulator/device:

```bash
MAVIO_RUN_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
./gradlew :mavio-android-test-host:connectedDebugAndroidTest
```

Expected: `BUILD SUCCESSFUL` and instrumentation output showing the lifecycle reached completion.

- [ ] **Step 9: Commit Task 4**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git add settings.gradle.kts build.gradle.kts mavio-android-test-host
git commit -m "test: add android real backend instrumentation host"
```

## Task 5: Cross-Platform Runner

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`

- [ ] **Step 1: Add the runner script**

Create `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

DEFAULT_BASE_URL="http://testing.api.mavio.ai:9000"
BASE_URL="${MAVIO_TEST_BASE_URL:-$DEFAULT_BASE_URL}"
VERIFICATION_CODE="${MAVIO_TEST_VERIFICATION_CODE:-037941}"
TEST_TIMEOUT_SECONDS="${MAVIO_TEST_TIMEOUT_SECONDS:-1800}"
ANDROID_BOOT_TIMEOUT_SECONDS="${MAVIO_ANDROID_BOOT_TIMEOUT_SECONDS:-240}"
ANDROID_REPO="${MAVIO_ANDROID_REPO:-/Users/leoqin/Developer/Mavio/mavio_android}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IOS_REPO="$(cd "$SCRIPT_DIR/.." && pwd -P)"
LOG_DIR="${MAVIO_TEST_LOG_DIR:-$IOS_REPO/.real-backend-test-logs/$(date +%Y%m%d-%H%M%S)}"
ANDROID_HOME_RESOLVED="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-${MAVIO_ANDROID_HOME:-$HOME/Library/Android/sdk}}}"

mkdir -p "$LOG_DIR"
export ANDROID_HOME="$ANDROID_HOME_RESOLVED"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

phase_names=()
phase_statuses=()
phase_logs=()

record_phase() {
  phase_names+=("$1")
  phase_statuses+=("$2")
  phase_logs+=("$3")
}

run_with_timeout() {
  local timeout_seconds="$1"
  shift

  ( "$@" ) &
  local pid="$!"
  local start now status
  start="$(date +%s)"

  while kill -0 "$pid" 2>/dev/null; do
    now="$(date +%s)"
    if (( now - start >= timeout_seconds )); then
      kill -TERM -- "-$pid" 2>/dev/null || true
      kill -TERM "$pid" 2>/dev/null || true
      sleep 2
      kill -KILL -- "-$pid" 2>/dev/null || true
      kill -KILL "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 1
  done

  set +e
  wait "$pid"
  status="$?"
  set -e
  return "$status"
}

run_phase() {
  local name="$1"
  local timeout_seconds="$2"
  shift 2
  local log_file="$LOG_DIR/${name// /_}.log"

  printf "\n==> %s\n" "$name"
  set +e
  run_with_timeout "$timeout_seconds" "$@" >"$log_file" 2>&1
  local status="$?"
  set -e

  if [[ "$status" -eq 0 ]]; then
    printf "PASS %s\n" "$name"
    record_phase "$name" "PASS" "$log_file"
  else
    printf "FAIL %s (status %s, log %s)\n" "$name" "$status" "$log_file" >&2
    tail -n 80 "$log_file" >&2 || true
    record_phase "$name" "FAIL" "$log_file"
  fi

  return "$status"
}

preflight() {
  printf "Base URL: %s\n" "$BASE_URL"
  printf "Verification code: %s\n" "$VERIFICATION_CODE"
  printf "iOS repo: %s\n" "$IOS_REPO"
  printf "Android repo: %s\n" "$ANDROID_REPO"
  printf "Logs: %s\n" "$LOG_DIR"

  command -v xcrun >/dev/null || { echo "missing xcrun"; return 1; }
  xcrun simctl help >/dev/null || { echo "missing simctl"; return 1; }
  [[ -x "$ANDROID_REPO/gradlew" ]] || { echo "missing Android Gradle wrapper at $ANDROID_REPO/gradlew"; return 1; }

  local android_home="$ANDROID_HOME_RESOLVED"
  [[ -x "$android_home/platform-tools/adb" ]] || { echo "missing adb under $android_home"; return 1; }
  [[ -x "$android_home/emulator/emulator" ]] || { echo "missing emulator under $android_home"; return 1; }

  if ! /usr/libexec/java_home -v 17 >/dev/null 2>&1 && ! command -v java >/dev/null 2>&1; then
    echo "missing JDK 17. Install JDK 17 or export JAVA_HOME before running Android Gradle tests."
    return 1
  fi
}

ensure_android_device() {
  if [[ -n "${MAVIO_ANDROID_DEVICE_ID:-}" ]]; then
    adb -s "$MAVIO_ANDROID_DEVICE_ID" wait-for-device
    return 0
  fi

  local booted
  booted="$(adb devices | awk 'NR > 1 && $2 == "device" { print $1; exit }')"
  if [[ -n "$booted" ]]; then
    export ANDROID_SERIAL="$booted"
    return 0
  fi

  local avd_name="${MAVIO_ANDROID_AVD_NAME:-MavioNetworkApiTest}"
  if ! emulator -list-avds | grep -qx "$avd_name"; then
    echo "No booted Android device and AVD '$avd_name' does not exist."
    echo "Create it in Android Studio or set MAVIO_ANDROID_DEVICE_ID to a booted device."
    return 1
  fi

  emulator -avd "$avd_name" -no-snapshot-save -no-boot-anim >"$LOG_DIR/android_emulator.log" 2>&1 &
  local emulator_pid="$!"
  trap 'kill "$emulator_pid" 2>/dev/null || true' EXIT

  adb wait-for-device
  local start now boot_completed
  start="$(date +%s)"
  while true; do
    boot_completed="$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
    if [[ "$boot_completed" == "1" ]]; then
      break
    fi
    now="$(date +%s)"
    if (( now - start > ANDROID_BOOT_TIMEOUT_SECONDS )); then
      adb devices -l >"$LOG_DIR/android_devices_timeout.log" 2>&1 || true
      adb logcat -d -t 300 >"$LOG_DIR/android_logcat_timeout.log" 2>&1 || true
      echo "Timed out waiting for Android emulator boot."
      return 124
    fi
    sleep 2
  done

  adb shell cmd package list packages >/dev/null
}

ios_cli_smoke() {
  cd "$IOS_REPO/Tools/MavioBackendSmoke"
  swift build
  MAVIO_TEST_BASE_URL="$BASE_URL" \
  MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
  .build/debug/MavioBackendSmoke
}

android_jvm_smoke() {
  cd "$ANDROID_REPO"
  MAVIO_RUN_REAL_BACKEND_TESTS=1 \
  MAVIO_TEST_BASE_URL="$BASE_URL" \
  MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
  ./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest
}

ios_app_xctest() {
  cd "$IOS_REPO"
  MAVIO_RUN_REAL_BACKEND_TESTS=1 \
  MAVIO_TEST_BASE_URL="$BASE_URL" \
  MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
  Scripts/run-real-backend-tests.sh
}

android_instrumentation() {
  ensure_android_device
  adb devices -l >"$LOG_DIR/android_devices_before_instrumentation.log" 2>&1 || true
  cd "$ANDROID_REPO"
  MAVIO_RUN_REAL_BACKEND_TESTS=1 \
  MAVIO_TEST_BASE_URL="$BASE_URL" \
  MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
  ./gradlew :mavio-android-test-host:connectedDebugAndroidTest
}

summarize() {
  printf "\n== Cross-platform real backend summary ==\n"
  local failed=0
  local index
  for index in "${!phase_names[@]}"; do
    printf "%-42s %s  %s\n" "${phase_names[$index]}" "${phase_statuses[$index]}" "${phase_logs[$index]}"
    if [[ "${phase_statuses[$index]}" != "PASS" ]]; then
      failed=1
    fi
  done

  if (( failed == 0 )); then
    printf "All requested phases passed.\n"
    return 0
  fi

  printf "One or more phases failed. Start with the first FAIL log above.\n" >&2
  return 1
}

run_phase "preflight" 120 preflight || {
  summarize
  exit 1
}

if [[ "${MAVIO_SKIP_IOS:-}" != "1" ]]; then
  run_phase "ios_cli_smoke" "$TEST_TIMEOUT_SECONDS" ios_cli_smoke || true
fi

if [[ "${MAVIO_SKIP_ANDROID:-}" != "1" ]]; then
  run_phase "android_jvm_smoke" "$TEST_TIMEOUT_SECONDS" android_jvm_smoke || true
fi

if [[ "${MAVIO_SKIP_DEVICE_TESTS:-}" != "1" && "${MAVIO_SKIP_IOS:-}" != "1" ]]; then
  run_phase "ios_app_xctest" "$TEST_TIMEOUT_SECONDS" ios_app_xctest || true
fi

if [[ "${MAVIO_SKIP_DEVICE_TESTS:-}" != "1" && "${MAVIO_SKIP_ANDROID:-}" != "1" ]]; then
  run_phase "android_instrumentation" "$TEST_TIMEOUT_SECONDS" android_instrumentation || true
fi

summarize
```

- [ ] **Step 2: Make the script executable**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
chmod +x Scripts/run-cross-platform-network-tests.sh
```

- [ ] **Step 3: Verify preflight reports the current JDK blocker**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios` on the current machine before JDK is fixed:

```bash
Scripts/run-cross-platform-network-tests.sh
```

Expected if Java is still unavailable: the preflight phase fails with `missing JDK 17` and the script exits with a non-zero status after printing the log path.

- [ ] **Step 4: Verify control-group-only mode after JDK is configured**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
MAVIO_SKIP_DEVICE_TESTS=1 \
MAVIO_RUN_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
Scripts/run-cross-platform-network-tests.sh
```

Expected after JDK is configured: iOS CLI smoke and Android JVM smoke pass, device phases are not run.

- [ ] **Step 5: Verify full cross-platform mode**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios` with iOS Simulator and Android Emulator support available:

```bash
MAVIO_RUN_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
Scripts/run-cross-platform-network-tests.sh
```

Expected: all phases pass and the summary lists PASS for preflight, iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation.

- [ ] **Step 6: Commit Task 5**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git add Scripts/run-cross-platform-network-tests.sh
git commit -m "test: add cross-platform real backend runner"
```

## Task 6: Documentation, Issue Slices, And Final Verification

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-real-backend-testing.md`
- Create local issues under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`
- Modify Android root gitlink in `/Users/leoqin/Developer/Mavio/mavio_ios` only if the Android repository is tracked as a submodule from the iOS repository and the implementation produced new Android commits.

- [ ] **Step 1: Add the operator guide**

Create `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-real-backend-testing.md`:

```markdown
# Real Backend Network Testing

## Default backend

The real backend tests target `http://testing.api.mavio.ai:9000` by default and use verification code `037941`.

## Fast control groups

Run both non-device control groups:

```sh
MAVIO_SKIP_DEVICE_TESTS=1 \
MAVIO_RUN_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
Scripts/run-cross-platform-network-tests.sh
```

If these pass but a device phase fails, prioritize Simulator, Emulator, app wiring, APK install, or XCTest/instrumentation diagnostics.

## Full synchronized run

Run all iOS and Android real-backend phases:

```sh
MAVIO_RUN_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
Scripts/run-cross-platform-network-tests.sh
```

## Toolchain requirements

- Xcode command line tools with `xcrun simctl`.
- Android SDK with `adb` and `emulator`.
- JDK 17 exported through `JAVA_HOME` or discoverable by the shell.
- Android Gradle wrapper under `/Users/leoqin/Developer/Mavio/mavio_android/gradlew`.

## Failure interpretation

- iOS CLI and Android JVM fail: backend contract or backend availability is the first suspect.
- One control group fails: platform network implementation is the first suspect.
- iOS CLI passes but XCTest fails: iOS Simulator or app wiring is the first suspect.
- Android JVM passes but instrumentation fails: Android Emulator, APK install, or app wiring is the first suspect.
- Preflight fails: fix the local toolchain before investigating backend behavior.

## Safety

The tests create disposable accounts and delete only accounts whose email and username match the current run. They do not use production and do not log raw JWTs by default.
```

- [ ] **Step 2: Create local issue slices after user approval**

Create these local issue files only after the user approves the slice breakdown:

```text
docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md
docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-instrumentation.md
docs/superpowers/issues/2026-06-26-cross-platform-real-backend-runner.md
docs/superpowers/issues/2026-06-26-cross-platform-real-backend-verification.md
```

Use these exact issue bodies:

`docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`

```markdown
# Cross-Platform Real Backend: Android JVM Smoke

## What to build

Add shared Android real-backend lifecycle support and an opt-in Android JVM smoke test that runs the disposable account lifecycle against `http://testing.api.mavio.ai:9000`.

## Acceptance criteria

- [ ] The Android root includes `:mavio-real-backend-test-support`.
- [ ] `:mavio-network` has an opt-in `RealBackendLifecycleSmokeTest`.
- [ ] The smoke test skips unless `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- [ ] The real backend run reaches the lifecycle completion step with verification code `037941`.
- [ ] Disposable account cleanup verifies identity before delete.

## Blocked by

None - can start immediately.
```

`docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-instrumentation.md`

```markdown
# Cross-Platform Real Backend: Android Instrumentation

## What to build

Add an Android instrumentation test host that runs the same disposable account lifecycle inside an emulator or Android device through app-networking wiring.

## Acceptance criteria

- [ ] The Android root includes `:mavio-android-test-host`.
- [ ] The test host builds debug and debugAndroidTest APKs.
- [ ] `RealBackendInstrumentedTest` skips unless real backend execution is enabled.
- [ ] The enabled instrumentation run uses the testing backend and fixed code `037941`.
- [ ] The test uses `MavioAPIClient` app wiring rather than making `:mavio-network` depend on Android APIs.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`
```

`docs/superpowers/issues/2026-06-26-cross-platform-real-backend-runner.md`

```markdown
# Cross-Platform Real Backend: Synchronized Runner

## What to build

Add a single iOS-side runner that executes iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation with explicit preflight diagnostics and simulator/emulator timeout handling.

## Acceptance criteria

- [ ] The runner checks Xcode, `simctl`, Android SDK, `adb`, `emulator`, Gradle wrapper, and JDK 17 before long-running phases.
- [ ] The runner supports control-group-only mode through `MAVIO_SKIP_DEVICE_TESTS=1`.
- [ ] The runner wraps iOS App XCTest through `Scripts/run-real-backend-tests.sh`.
- [ ] The runner starts or validates an Android emulator/device before instrumentation.
- [ ] The final summary reports PASS or FAIL for each phase and includes log paths.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`
- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-instrumentation.md`
```

`docs/superpowers/issues/2026-06-26-cross-platform-real-backend-verification.md`

```markdown
# Cross-Platform Real Backend: Documentation And Verification

## What to build

Document how to run and interpret the synchronized real-backend tests, then collect final verification evidence for both platforms.

## Acceptance criteria

- [ ] `docs/network-real-backend-testing.md` documents default backend, fixed code, control-group mode, full mode, toolchain requirements, and failure interpretation.
- [ ] Android Gradle unit tests pass.
- [ ] Android JVM real backend smoke passes or reports the exact local blocker.
- [ ] Android instrumentation passes or reports the exact emulator/toolchain blocker.
- [ ] iOS package tests, iOS CLI smoke, iOS App XCTest, and the synchronized runner pass or report the exact local blocker.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-runner.md`
```

- [ ] **Step 3: Run final Android verification**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-network:test :mavio-app-networking:test
MAVIO_RUN_REAL_BACKEND_TESTS=1 MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 MAVIO_TEST_VERIFICATION_CODE=037941 ./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest
MAVIO_RUN_REAL_BACKEND_TESTS=1 MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 MAVIO_TEST_VERIFICATION_CODE=037941 ./gradlew :mavio-android-test-host:connectedDebugAndroidTest
```

Expected after toolchain and emulator are available: all commands report `BUILD SUCCESSFUL`.

- [ ] **Step 4: Run final iOS verification**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
swift test --package-path Packages/MavioNetwork
Tools/MavioBackendSmoke/.build/debug/MavioBackendSmoke
Scripts/run-real-backend-tests.sh
Scripts/run-cross-platform-network-tests.sh
```

Expected: Swift package tests pass, iOS CLI smoke passes, iOS App XCTest passes, and the synchronized runner reports all requested phases PASS.

- [ ] **Step 5: Commit documentation and final pointers**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git add docs/network-real-backend-testing.md docs/superpowers/issues
git commit -m "docs: document cross-platform real backend testing"
```

If Android is tracked as a submodule from the iOS repository, also commit the updated gitlink:

```bash
git add mavio-network
git commit -m "chore: update android network test pointer"
```

## Self-Review Checklist

- Spec coverage: Android JVM smoke is covered by Tasks 1-2; app-wiring factory and instrumentation host are covered by Tasks 3-4; synchronized runner and simulator/emulator governance are covered by Task 5; documentation, issue slices, and final verification are covered by Task 6.
- Placeholder scan: this plan uses no incomplete sections or deferred implementation steps.
- Type consistency: `RealBackendConfiguration`, `DisposableRealBackendAccount`, `MutableBearerAuthSession`, and `RealBackendLifecycleRunner` are defined in Task 1 before use by Tasks 2 and 4.
- Safety: every destructive real-backend phase is gated by `MAVIO_RUN_REAL_BACKEND_TESTS=1`, generates a disposable account, and verifies identity before cleanup.
