# Mavio Backend 0.4.2 Contract Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Synchronize the iOS and Android Mavio network SDK business API surface with the Volobackend `0.4.2` OpenAPI document.

**Architecture:** Keep the existing transport, auth, retry, header, cookie, and backend error pipeline unchanged. Extend only SDK models, endpoint factories, focused unit tests, and safe smoke-test support so both platforms expose the same documented contract.

**Tech Stack:** Swift Package Manager, XCTest, Swift Codable; Gradle Kotlin/JVM, Kotlin serialization, kotlin.test; existing `Endpoint<Response>` abstractions.

## Execution Status

Complete as of 2026-07-01. The implemented diff covers the iOS and Android SDK models, endpoint factories, focused backend API contract tests, and safe real-backend smoke support for `credits/today` and required invite metadata. Android contract docs did not require endpoint-list changes. Manual curl probes were not run in this local verification pass.

Verification completed:

- `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests --quiet`
- `swift test --package-path Packages/MavioNetwork --quiet`
- `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.MavioBackendApiTest' --rerun-tasks`
- `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --rerun-tasks`
- Scoped diff checks for the modified iOS and Android network files.

---

## File Structure

- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`
  - Add reset-password, invite, profile update, unit, and profile view models.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
  - Add new user endpoint factories and payload-based profile update overload.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
  - Add missing fixed `MavioCorePath` cases if not already present.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`
  - Add contract tests for the new backend shapes.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
  - Add safe assertions for newly required `UserView` fields if needed.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioApiModels.kt`
  - Add equivalent Kotlin serialization models and enums.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`
  - Add equivalent endpoint factories.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkDestination.kt`
  - Add missing fixed `MavioCorePath` entries if not already present.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt`
  - Add mirrored contract tests.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
  - Add safe assertions for newly required `UserView` fields if needed.

Before any implementation, run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
```

Expected: existing unrelated dirty files may be present. Do not revert them. Stage or modify only files required for this contract sync.

### Task 1: iOS SDK Contract Sync

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`

- [ ] **Step 1: Write failing iOS contract tests**

Add tests to `MavioBackendAPITests`.

```swift
func testResetPasswordPurposeAndPayloadEncodeDocumentedShape() throws {
    let purposeData = try JSONEncoder().encode(RequestCodePayload(
        email: "user@example.com",
        purpose: .resetPassword
    ))
    XCTAssertEqual(try jsonObject(from: purposeData), [
        "email": "user@example.com",
        "purpose": "ResetPassword"
    ])

    let endpoint = MavioUserAPI.resetPassword(
        email: "user@example.com",
        code: "037941",
        newPasswordHash: String(repeating: "b", count: 64)
    )

    assertMavioEndpoint(endpoint, path: "/users/password/reset", method: .post, auth: .none)
    XCTAssertEqual(try jsonObject(from: endpoint), [
        "email": "user@example.com",
        "code": "037941",
        "new_password_hash": String(repeating: "b", count: 64)
    ])
}

func testProfileUpdatePayloadEncodesOnlySuppliedDocumentedFields() throws {
    let endpoint = MavioUserAPI.updateProfile(UpdateProfilePayload(
        username: "new_name",
        birthday: "1990-01-02",
        gender: .undisclosed,
        dominantHand: .right,
        height: HeightInput(value: 180, unit: .centimeters),
        weight: WeightInput(value: 72.5, unit: .kilograms),
        ntrp: 4.5
    ))

    assertMavioEndpoint(endpoint, path: "/users/me", method: .patch, auth: .refreshable)
    XCTAssertEqual(try jsonObject(from: endpoint), [
        "username": "new_name",
        "birthday": "1990-01-02",
        "gender": "undisclosed",
        "dominant_hand": "right",
        "height": [
            "value": 180,
            "unit": "cm"
        ],
        "weight": [
            "value": 72.5,
            "unit": "kg"
        ],
        "ntrp": 4.5
    ])
}

func testProfileUpdatePayloadOmitsNilFields() throws {
    let endpoint = MavioUserAPI.updateProfile(UpdateProfilePayload(username: "new_name"))

    XCTAssertEqual(try jsonObject(from: endpoint), [
        "username": "new_name"
    ])
}

func testUserViewDecodesInviteAndAthleticProfileFields() throws {
    let data = """
    {"id":"018f6f24-0000-7000-8000-000000000001","username":"leo","email":"leo@example.com","apple_linked":true,"has_password":true,"credit_balance":42,"invite_code":"ABC234","invite_redeemed":false,"birthday":"1990-01-02","gender":"male","dominant_hand":"left","height":{"value":181,"unit":"cm"},"weight":{"value":75.5,"unit":"kg"},"ntrp":4.5,"created_at":"2026-06-23T21:06:00+08:00","updated_at":"2026-06-24T21:06:00+08:00"}
    """.data(using: .utf8)!

    let user = try JSONDecoder().decode(UserView.self, from: data)

    XCTAssertEqual(user.inviteCode, "ABC234")
    XCTAssertFalse(user.inviteRedeemed)
    XCTAssertEqual(user.birthday, "1990-01-02")
    XCTAssertEqual(user.gender, "male")
    XCTAssertEqual(user.dominantHand, "left")
    XCTAssertEqual(user.height, HeightView(value: 181, unit: "cm"))
    XCTAssertEqual(user.weight, WeightView(value: 75.5, unit: "kg"))
    XCTAssertEqual(user.ntrp, 4.5)
}

func testNewUserEndpointFactoriesUseDocumentedContracts() throws {
    assertMavioEndpoint(MavioUserAPI.listCreditsToday(), path: "/users/me/credits/today", method: .get, auth: .refreshable)

    let invite = MavioUserAPI.redeemInvite(code: "ABC234")
    assertMavioEndpoint(invite, path: "/users/me/invite/redeem", method: .post, auth: .refreshable)
    XCTAssertEqual(try jsonObject(from: invite), [
        "code": "ABC234"
    ])
}
```

- [ ] **Step 2: Run RED test command**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter MavioBackendAPITests
```

Expected: fail to compile because `.resetPassword`, new payload/profile types, new `UserView` fields, and new endpoint factories do not exist yet.

- [ ] **Step 3: Implement iOS model additions**

Update `MavioAPIModels.swift` with the new public API.

```swift
public struct ResetPasswordPayload: Codable, Equatable, Sendable {
    public let email: String
    public let code: String
    public let newPasswordHash: String

    public init(email: String, code: String, newPasswordHash: String) {
        self.email = email
        self.code = code
        self.newPasswordHash = newPasswordHash
    }

    private enum CodingKeys: String, CodingKey {
        case email
        case code
        case newPasswordHash = "new_password_hash"
    }
}

public struct RedeemInvitePayload: Codable, Equatable, Sendable {
    public let code: String

    public init(code: String) {
        self.code = code
    }
}

public enum GenderInput: String, Codable, Equatable, Sendable {
    case male
    case female
    case undisclosed
}

public enum DominantHandInput: String, Codable, Equatable, Sendable {
    case left
    case right
}

public enum HeightUnitInput: String, Codable, Equatable, Sendable {
    case centimeters = "cm"
    case feetInches = "ft_in"
}

public enum WeightUnitInput: String, Codable, Equatable, Sendable {
    case kilograms = "kg"
    case pounds = "lb"
}

public struct HeightInput: Codable, Equatable, Sendable {
    public let value: Int
    public let unit: HeightUnitInput

    public init(value: Int, unit: HeightUnitInput) {
        self.value = value
        self.unit = unit
    }
}

public struct WeightInput: Codable, Equatable, Sendable {
    public let value: Double
    public let unit: WeightUnitInput

    public init(value: Double, unit: WeightUnitInput) {
        self.value = value
        self.unit = unit
    }
}

public struct HeightView: Codable, Equatable, Sendable {
    public let value: Int
    public let unit: String

    public init(value: Int, unit: String) {
        self.value = value
        self.unit = unit
    }
}

public struct WeightView: Codable, Equatable, Sendable {
    public let value: Double
    public let unit: String

    public init(value: Double, unit: String) {
        self.value = value
        self.unit = unit
    }
}
```

Replace `UpdateProfilePayload` with optional fields and add `.resetPassword` to `CodePurpose`.

```swift
public struct UpdateProfilePayload: Codable, Equatable, Sendable {
    public let username: String?
    public let birthday: String?
    public let gender: GenderInput?
    public let dominantHand: DominantHandInput?
    public let height: HeightInput?
    public let weight: WeightInput?
    public let ntrp: Double?

    public init(
        username: String? = nil,
        birthday: String? = nil,
        gender: GenderInput? = nil,
        dominantHand: DominantHandInput? = nil,
        height: HeightInput? = nil,
        weight: WeightInput? = nil,
        ntrp: Double? = nil
    ) {
        self.username = username
        self.birthday = birthday
        self.gender = gender
        self.dominantHand = dominantHand
        self.height = height
        self.weight = weight
        self.ntrp = ntrp
    }

    private enum CodingKeys: String, CodingKey {
        case username
        case birthday
        case gender
        case dominantHand = "dominant_hand"
        case height
        case weight
        case ntrp
    }
}

public enum CodePurpose: String, Codable, Equatable, Sendable {
    case register = "Register"
    case changeEmail = "ChangeEmail"
    case resetPassword = "ResetPassword"
}
```

Extend `UserView` with documented fields and coding keys:

```swift
public let inviteCode: String
public let inviteRedeemed: Bool
public let birthday: String?
public let gender: String?
public let dominantHand: String?
public let height: HeightView?
public let weight: WeightView?
public let ntrp: Double?
```

Add matching initializer parameters and coding keys:

```swift
case inviteCode = "invite_code"
case inviteRedeemed = "invite_redeemed"
case birthday
case gender
case dominantHand = "dominant_hand"
case height
case weight
case ntrp
```

- [ ] **Step 4: Implement iOS endpoint factories**

Add missing fixed paths to `MavioCorePath` if absent:

```swift
case currentUserCreditsToday = "/users/me/credits/today"
case currentUserInviteRedeem = "/users/me/invite/redeem"
case resetPassword = "/users/password/reset"
```

Update `MavioUserAPI.swift`:

```swift
public static func updateProfile(_ payload: UpdateProfilePayload) -> Endpoint<UserView> {
    Endpoint(
        destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
        method: .patch,
        task: .body(.json(payload)),
        cachePolicy: .noStore,
        responseDecoder: .json()
    )
}

public static func updateProfile(username: String) -> Endpoint<UserView> {
    updateProfile(UpdateProfilePayload(username: username))
}

public static func listCreditsToday() -> Endpoint<[CreditChangeView]> {
    Endpoint(
        destination: .mavio(path: MavioCorePath.currentUserCreditsToday.mavioPath, auth: .refreshable),
        method: .get,
        cachePolicy: .noStore,
        responseDecoder: .json()
    )
}

public static func redeemInvite(code: String) -> Endpoint<UserView> {
    Endpoint(
        destination: .mavio(path: MavioCorePath.currentUserInviteRedeem.mavioPath, auth: .refreshable),
        method: .post,
        task: .body(.json(RedeemInvitePayload(code: code))),
        cachePolicy: .noStore,
        responseDecoder: .json()
    )
}

public static func resetPassword(email: String, code: String, newPasswordHash: String) -> Endpoint<EmptyResponse> {
    Endpoint(
        destination: .mavio(path: MavioCorePath.resetPassword.mavioPath, auth: .none),
        method: .post,
        task: .body(.json(ResetPasswordPayload(
            email: email,
            code: code,
            newPasswordHash: newPasswordHash
        ))),
        cachePolicy: .noStore,
        responseDecoder: .empty
    )
}
```

- [ ] **Step 5: Run GREEN test command**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter MavioBackendAPITests
```

Expected: `MavioBackendAPITests` passes.

- [ ] **Step 6: Run iOS package regression**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
```

Expected: package test suite passes or any failures are unrelated pre-existing dirty work; investigate before continuing.

### Task 2: Android SDK Contract Sync

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioApiModels.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkDestination.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt`

- [ ] **Step 1: Write failing Android contract tests**

Add tests to `MavioBackendApiTest`.

```kotlin
@Test
fun `reset password purpose payload and endpoint use documented contract`() {
    val requestCode = json.encodeToString(
        RequestCodePayload(email = "user@example.com", purpose = CodePurpose.ResetPassword)
    )
    assertEquals("""{"email":"user@example.com","purpose":"ResetPassword"}""", requestCode)

    val endpoint = MavioUserApi.resetPassword(
        email = "user@example.com",
        code = "037941",
        newPasswordHash = "b".repeat(64)
    )

    assertMavioEndpoint(endpoint, "/users/password/reset", "POST", MavioAuthPolicy.None)
    assertEquals(
        """{"email":"user@example.com","code":"037941","new_password_hash":"${"b".repeat(64)}"}""",
        endpointBodyJson(endpoint)
    )
}

@Test
fun `profile update payload encodes only supplied documented fields`() {
    val endpoint = MavioUserApi.updateProfile(
        UpdateProfilePayload(
            username = "new_name",
            birthday = "1990-01-02",
            gender = GenderInput.Undisclosed,
            dominantHand = DominantHandInput.Right,
            height = HeightInput(value = 180, unit = HeightUnitInput.Centimeters),
            weight = WeightInput(value = 72.5, unit = WeightUnitInput.Kilograms),
            ntrp = 4.5
        )
    )

    assertMavioEndpoint(endpoint, "/users/me", "PATCH", MavioAuthPolicy.Refreshable)
    assertEquals(
        """{"username":"new_name","birthday":"1990-01-02","gender":"undisclosed","dominant_hand":"right","height":{"value":180,"unit":"cm"},"weight":{"value":72.5,"unit":"kg"},"ntrp":4.5}""",
        endpointBodyJson(endpoint)
    )
}

@Test
fun `profile update payload omits null fields`() {
    val endpoint = MavioUserApi.updateProfile(UpdateProfilePayload(username = "new_name"))

    assertEquals("""{"username":"new_name"}""", endpointBodyJson(endpoint))
}

@Test
fun `user view decodes invite and athletic profile fields`() = runTest {
    val decoded = ResponseDecoder.json(UserView.serializer()).decode(
        HttpResponseMetadata(statusCode = 200, headers = emptyMap()),
        """{"id":"018f6f24-0000-7000-8000-000000000001","username":"leo","email":"leo@example.com","apple_linked":true,"has_password":true,"credit_balance":42,"invite_code":"ABC234","invite_redeemed":false,"birthday":"1990-01-02","gender":"male","dominant_hand":"left","height":{"value":181,"unit":"cm"},"weight":{"value":75.5,"unit":"kg"},"ntrp":4.5,"created_at":"2026-06-23T21:06:00+08:00","updated_at":"2026-06-24T21:06:00+08:00"}""".encodeToByteArray()
    )

    assertEquals("ABC234", decoded.inviteCode)
    assertEquals(false, decoded.inviteRedeemed)
    assertEquals("1990-01-02", decoded.birthday)
    assertEquals("male", decoded.gender)
    assertEquals("left", decoded.dominantHand)
    assertEquals(HeightView(value = 181, unit = "cm"), decoded.height)
    assertEquals(WeightView(value = 75.5, unit = "kg"), decoded.weight)
    assertEquals(4.5, decoded.ntrp)
}

@Test
fun `new user endpoint factories use documented contracts`() {
    assertMavioEndpoint(MavioUserApi.listCreditsToday(), "/users/me/credits/today", "GET", MavioAuthPolicy.Refreshable)

    val invite = MavioUserApi.redeemInvite("ABC234")
    assertMavioEndpoint(invite, "/users/me/invite/redeem", "POST", MavioAuthPolicy.Refreshable)
    assertEquals("""{"code":"ABC234"}""", endpointBodyJson(invite))
}
```

Add a local helper if no body helper exists:

```kotlin
@Suppress("UNCHECKED_CAST")
private fun endpointBodyJson(endpoint: Endpoint<*>): String {
    val body = (endpoint.task as NetworkTask.Body).body as RequestBody.Json<Any?>
    return json.encodeToString(body.serializer as kotlinx.serialization.KSerializer<Any?>, body.value)
}
```

- [ ] **Step 2: Run RED test command**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network && ./gradlew test --tests com.mavio.network.MavioBackendApiTest
```

Expected: compile fails because new enum values, models, fields, and factories do not exist yet.

- [ ] **Step 3: Implement Android model additions**

Update `MavioApiModels.kt`.

```kotlin
@Serializable
data class ResetPasswordPayload(
    val email: String,
    val code: String,
    @SerialName("new_password_hash")
    val newPasswordHash: String
)

@Serializable
data class RedeemInvitePayload(val code: String)

@Serializable
enum class GenderInput {
    @SerialName("male")
    Male,
    @SerialName("female")
    Female,
    @SerialName("undisclosed")
    Undisclosed
}

@Serializable
enum class DominantHandInput {
    @SerialName("left")
    Left,
    @SerialName("right")
    Right
}

@Serializable
enum class HeightUnitInput {
    @SerialName("cm")
    Centimeters,
    @SerialName("ft_in")
    FeetInches
}

@Serializable
enum class WeightUnitInput {
    @SerialName("kg")
    Kilograms,
    @SerialName("lb")
    Pounds
}

@Serializable
data class HeightInput(val value: Int, val unit: HeightUnitInput)

@Serializable
data class WeightInput(val value: Double, val unit: WeightUnitInput)

@Serializable
data class HeightView(val value: Int, val unit: String)

@Serializable
data class WeightView(val value: Double, val unit: String)
```

Replace `UpdateProfilePayload` and add `ResetPassword`:

```kotlin
@Serializable
data class UpdateProfilePayload(
    val username: String? = null,
    val birthday: String? = null,
    val gender: GenderInput? = null,
    @SerialName("dominant_hand")
    val dominantHand: DominantHandInput? = null,
    val height: HeightInput? = null,
    val weight: WeightInput? = null,
    val ntrp: Double? = null
)

@Serializable
enum class CodePurpose {
    @SerialName("Register")
    Register,

    @SerialName("ChangeEmail")
    ChangeEmail,

    @SerialName("ResetPassword")
    ResetPassword
}
```

Extend `UserView`:

```kotlin
@SerialName("invite_code")
val inviteCode: String,
@SerialName("invite_redeemed")
val inviteRedeemed: Boolean,
val birthday: String? = null,
val gender: String? = null,
@SerialName("dominant_hand")
val dominantHand: String? = null,
val height: HeightView? = null,
val weight: WeightView? = null,
val ntrp: Double? = null,
```

- [ ] **Step 4: Implement Android endpoint factories**

Add missing fixed paths to `MavioCorePath` if absent:

```kotlin
CurrentUserCreditsToday("/users/me/credits/today"),
CurrentUserInviteRedeem("/users/me/invite/redeem"),
ResetPassword("/users/password/reset"),
```

Update `MavioUserApi.kt`:

```kotlin
fun updateProfile(payload: UpdateProfilePayload): Endpoint<UserView> {
    return Endpoint(
        destination = NetworkDestination.Mavio(MavioCorePath.CurrentUser.mavioPath, MavioAuthPolicy.Refreshable),
        method = HttpMethod.Patch,
        task = NetworkTask.Body(RequestBody.Json(payload, UpdateProfilePayload.serializer())),
        cachePolicy = EndpointCachePolicy.NoStore,
        responseDecoder = ResponseDecoder.json(UserView.serializer())
    )
}

fun updateProfile(username: String): Endpoint<UserView> {
    return updateProfile(UpdateProfilePayload(username = username))
}

fun listCreditsToday(): Endpoint<List<CreditChangeView>> {
    return Endpoint(
        destination = NetworkDestination.Mavio(MavioCorePath.CurrentUserCreditsToday.mavioPath, MavioAuthPolicy.Refreshable),
        method = HttpMethod.Get,
        cachePolicy = EndpointCachePolicy.NoStore,
        responseDecoder = ResponseDecoder.json(ListSerializer(CreditChangeView.serializer()))
    )
}

fun redeemInvite(code: String): Endpoint<UserView> {
    return Endpoint(
        destination = NetworkDestination.Mavio(MavioCorePath.CurrentUserInviteRedeem.mavioPath, MavioAuthPolicy.Refreshable),
        method = HttpMethod.Post,
        task = NetworkTask.Body(RequestBody.Json(RedeemInvitePayload(code), RedeemInvitePayload.serializer())),
        cachePolicy = EndpointCachePolicy.NoStore,
        responseDecoder = ResponseDecoder.json(UserView.serializer())
    )
}

fun resetPassword(email: String, code: String, newPasswordHash: String): Endpoint<EmptyResponse> {
    return Endpoint(
        destination = NetworkDestination.Mavio(MavioCorePath.ResetPassword.mavioPath, MavioAuthPolicy.None),
        method = HttpMethod.Post,
        task = NetworkTask.Body(
            RequestBody.Json(
                ResetPasswordPayload(email, code, newPasswordHash),
                ResetPasswordPayload.serializer()
            )
        ),
        cachePolicy = EndpointCachePolicy.NoStore,
        responseDecoder = ResponseDecoder.empty()
    )
}
```

- [ ] **Step 5: Run GREEN test command**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network && ./gradlew test --tests com.mavio.network.MavioBackendApiTest
```

Expected: `MavioBackendApiTest` passes.

- [ ] **Step 6: Run Android package regression**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network && ./gradlew test
```

Expected: package test suite passes or any failures are unrelated pre-existing dirty work; investigate before continuing.

### Task 3: Cross-Platform Smoke Support And Verification

**Files:**
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [ ] **Step 1: Add safe smoke assertions only if fixtures require them**

If real-backend lifecycle tests already fetch `UserView`, add assertions that required invite fields are non-empty/available without mutating account state.

iOS assertion shape:

```swift
XCTAssertFalse(profile.inviteCode.isEmpty)
_ = profile.inviteRedeemed
```

Android assertion shape:

```kotlin
if (profile.inviteCode.isEmpty()) {
    throw RealBackendLifecycleError.ProfileInviteCodeMissing
}
```

Do not add automatic invite redemption or password reset steps.

- [ ] **Step 2: Update Android contract docs if stale**

If `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md` lists SDK endpoints, add:

```markdown
- `GET /users/me/credits/today`
- `POST /users/me/invite/redeem`
- `POST /users/password/reset`
```

- [ ] **Step 3: Run targeted cross-platform tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter MavioBackendAPITests
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network && ./gradlew test --tests com.mavio.network.MavioBackendApiTest
```

Expected: both targeted contract suites pass.

- [ ] **Step 4: Run broader regressions**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network && ./gradlew test
```

Expected: both package suites pass.

- [ ] **Step 5: Manual route probes without state mutation**

Run:

```bash
curl -i --max-time 15 -u "${MAVIO_TEST_USERNAME}:${MAVIO_TEST_PASSWORD}" http://testing.api.mavio.ai:9000/users/password/reset
curl -i --max-time 15 -u "${MAVIO_TEST_USERNAME}:${MAVIO_TEST_PASSWORD}" http://testing.api.mavio.ai:9000/users/me/credits/today
curl -i --max-time 15 -u "${MAVIO_TEST_USERNAME}:${MAVIO_TEST_PASSWORD}" http://testing.api.mavio.ai:9000/users/me/invite/redeem
```

Expected: routes exist and return method/auth errors, not transport errors. Do not send mutating valid bodies.

- [ ] **Step 6: Final diff review**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios diff -- docs/superpowers/specs/2026-07-01-mavio-backend-0-4-2-contract-sync-design.md docs/superpowers/plans/2026-07-01-mavio-backend-0-4-2-contract-sync.md MavioTests/RealBackendLifecycleTests.swift
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork diff -- Sources/MavioNetwork/MavioAPIModels.swift Sources/MavioNetwork/MavioUserAPI.swift Sources/MavioNetwork/Core/NetworkDestination.swift Tests/MavioNetworkTests/MavioBackendAPITests.swift
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff -- src/main/kotlin/com/mavio/network/mavio/MavioApiModels.kt src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt src/main/kotlin/com/mavio/network/core/NetworkDestination.kt src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt
```

Expected: diffs are limited to the contract sync and the documentation created by this plan.

## Self-Review

Spec coverage:

- New reset password purpose and endpoint: Task 1 and Task 2 tests and model/factory steps.
- Today credits endpoint: Task 1 and Task 2 endpoint factory tests.
- Invite redemption endpoint: Task 1 and Task 2 endpoint factory tests.
- Full profile update payload: Task 1 and Task 2 payload encoding tests.
- New user fields: Task 1 and Task 2 decode tests.
- Safe smoke support: Task 3.

Placeholder scan:

- No `TBD`, `TODO`, or unspecified implementation steps remain.

Type consistency:

- iOS uses `ResetPasswordPayload`, `RedeemInvitePayload`, `HeightInput`, `WeightInput`, `HeightView`, `WeightView`, `GenderInput`, `DominantHandInput`, `HeightUnitInput`, `WeightUnitInput`.
- Android uses the same conceptual names in Kotlin.
- Existing username update conveniences remain on both platforms.
