# Mavio Backend SDK Adaptation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Adapt the iOS network package to the Scalar/OpenAPI backend contract by making `Packages/MavioNetwork` expose Mavio SDK endpoint factories and models, strict new client headers, and Bearer-only session refresh.

**Architecture:** Keep the hardened endpoint pipeline, auth retry, cookie isolation, and backend error parsing in place. Add backend business contract files inside `Packages/MavioNetwork`, migrate Mavio client headers to the documented names, and update App wiring so refresh uses `/sessions/current/refresh` with the current Bearer token but without recursive refresh.

**Tech Stack:** Swift 5.10, Swift Package Manager, XCTest, Xcode project tests, existing `MavioNetwork.Endpoint<Response>` and `NetworkClient`.

---

## File Structure

- Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`
  - Owns SDK models from the backend document: auth payloads, JWT response, user/session/credit views, verification purpose, and request payloads.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift`
  - Owns session endpoint factories: sign in, list sessions, sign out, refresh, revoke session.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
  - Owns user endpoint factories: me, update profile, account deletion, credits, email, password.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift`
  - Owns verification-code endpoint factories.
- Create `Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`
  - Covers SDK model encoding/decoding and endpoint factory contracts.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Support/DeviceInfoProviding.swift`
  - Replace old header data properties with the documented App header data.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
  - Emit only `X-App-Code`, `X-App-Version`, `X-App-Platform`, `X-App-Platform-Version`, and `X-App-Time` for Mavio destinations.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
  - Update `MavioCorePath.refreshToken` and add fixed session paths used by SDK factories.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
  - Update request-header tests and `StaticDeviceInfoProvider` construction.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Update `StaticDeviceInfoProvider` call sites after protocol migration.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
  - Update `StaticDeviceInfoProvider` call sites and refresh-path expectations if present.
- Modify `Mavio/Networking/AppDeviceInfoProvider.swift`
  - Conform to the new `DeviceInfoProviding` contract without `UIDevice.current`.
- Modify `Mavio/Networking/AppAuthSessionCoordinator.swift`
  - Load `JwtDetail`, convert it to App `Token`, and preserve refresh commit staging.
- Modify `Mavio/Networking/NetworkClient.swift`
  - Build the refresh client so `/sessions/current/refresh` receives the current Bearer token without recursive refresh.
- Modify `MavioTests/NetworkWiringTests.swift`
  - Update App wiring tests for new device info, refresh path, and refresh Authorization behavior.

Before implementation, run `git status --short` and `git -C Packages/MavioNetwork status --short`. The package already has unrelated uncommitted changes. Stage only paths intentionally changed for each task. If a file contains pre-existing unrelated edits and the task also needs that file, preserve both and mention the mixed ownership in the task report.

---

### Task 1: Add Mavio SDK Models And Endpoint Factories

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift`
- Create: `Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`

- [ ] **Step 1: Write failing SDK model and endpoint tests**

Create `Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`:

```swift
import Foundation
import XCTest
@testable import MavioNetwork

final class MavioBackendAPITests: XCTestCase {
    func testJwtDetailDecodesBackendShapeAndExposesExpiryDate() throws {
        let data = #"{"token":"jwt-token","token_type":"Bearer","expires_at":1770000000}"#.data(using: .utf8)!

        let jwt = try JSONDecoder().decode(JwtDetail.self, from: data)

        XCTAssertEqual(jwt.token, "jwt-token")
        XCTAssertEqual(jwt.tokenType, "Bearer")
        XCTAssertEqual(jwt.expiresAtUnixSeconds, 1_770_000_000)
        XCTAssertEqual(jwt.expiresAtDate, Date(timeIntervalSince1970: 1_770_000_000))
    }

    func testAuthPayloadEmailPasswordEncodesExternalVariantKey() throws {
        let data = try JSONEncoder().encode(AuthPayload.emailPassword(
            email: "user@example.com",
            passwordHash: String(repeating: "a", count: 64)
        ))

        XCTAssertEqual(jsonObject(from: data), [
            "EmailPassword": [
                "email": "user@example.com",
                "password_hash": String(repeating: "a", count: 64)
            ]
        ])
    }

    func testAuthPayloadEmailRegisterEncodesExternalVariantKey() throws {
        let data = try JSONEncoder().encode(AuthPayload.emailRegister(
            email: "user@example.com",
            passwordHash: "hash",
            code: "123456",
            username: "mavio_user"
        ))

        XCTAssertEqual(jsonObject(from: data), [
            "EmailRegister": [
                "email": "user@example.com",
                "password_hash": "hash",
                "code": "123456",
                "username": "mavio_user"
            ]
        ])
    }

    func testAuthPayloadAppleOmitsNilUsername() throws {
        let data = try JSONEncoder().encode(AuthPayload.apple(
            identityToken: "apple-token",
            username: nil
        ))

        XCTAssertEqual(jsonObject(from: data), [
            "Apple": [
                "identity_token": "apple-token"
            ]
        ])
    }

    func testSessionEndpointFactoriesUseDocumentedPathsMethodsAndAuthPolicies() throws {
        assertMavioEndpoint(
            MavioAuthAPI.signIn(.emailPassword(email: "u@example.com", passwordHash: "hash")),
            path: "/sessions",
            method: .post,
            auth: .none
        )
        assertMavioEndpoint(MavioAuthAPI.listSessions(), path: "/sessions", method: .get, auth: .refreshable)
        assertMavioEndpoint(MavioAuthAPI.signOut(), path: "/sessions/current", method: .delete, auth: .refreshable)
        assertMavioEndpoint(MavioAuthAPI.refreshSession(), path: "/sessions/current/refresh", method: .post, auth: .noRefresh)
        assertMavioEndpoint(MavioAuthAPI.revokeSession(id: "018f6f24-0000-7000-8000-000000000001"), path: "/sessions/018f6f24-0000-7000-8000-000000000001", method: .delete, auth: .refreshable)
    }

    func testUserEndpointFactoriesUseDocumentedPathsMethodsAndAuthPolicies() throws {
        assertMavioEndpoint(MavioUserAPI.me(), path: "/users/me", method: .get, auth: .refreshable)
        assertMavioEndpoint(MavioUserAPI.updateProfile(username: "new_name"), path: "/users/me", method: .patch, auth: .refreshable)
        assertMavioEndpoint(MavioUserAPI.deleteAccount(), path: "/users/me", method: .delete, auth: .refreshable)
        assertMavioEndpoint(MavioUserAPI.listCredits(), path: "/users/me/credits", method: .get, auth: .refreshable)
        assertMavioEndpoint(MavioUserAPI.changeEmail(email: "new@example.com", code: "123456"), path: "/users/me/email", method: .put, auth: .refreshable)
        assertMavioEndpoint(MavioUserAPI.bindEmail(email: "new@example.com", passwordHash: "hash", code: "123456"), path: "/users/me/email/bind", method: .post, auth: .refreshable)
        assertMavioEndpoint(MavioUserAPI.changePassword(oldPasswordHash: "old", newPasswordHash: "new"), path: "/users/me/password", method: .put, auth: .refreshable)
    }

    func testVerificationEndpointFactoryUsesDocumentedPathAndBody() throws {
        let endpoint = MavioVerificationAPI.requestCode(email: "user@example.com", purpose: .register)

        assertMavioEndpoint(endpoint, path: "/verifications", method: .post, auth: .none)

        guard case .body = endpoint.task else {
            return XCTFail("Verification request must have a JSON body")
        }
    }

    func testDocumentedViewModelsDecodeSnakeCaseFields() throws {
        let userData = """
        {"id":"018f6f24-0000-7000-8000-000000000001","username":"leo","email":null,"apple_linked":true,"has_password":false,"credit_balance":42,"created_at":"2026-06-23T21:06:00+08:00","updated_at":"2026-06-24T21:06:00+08:00"}
        """.data(using: .utf8)!
        let sessionData = """
        {"id":"018f6f24-0000-7000-8000-000000000002","device_label":"iPhone","created_at":"2026-06-23T21:06:00+08:00","last_seen_at":"2026-06-24T21:06:00+08:00","current":true}
        """.data(using: .utf8)!
        let creditData = """
        {"id":"018f6f24-0000-7000-8000-000000000003","delta":10,"reason":"signup","balance_after":52,"created_at":"2026-06-23T21:06:00+08:00"}
        """.data(using: .utf8)!

        let user = try JSONDecoder().decode(UserView.self, from: userData)
        let session = try JSONDecoder().decode(SessionView.self, from: sessionData)
        let credit = try JSONDecoder().decode(CreditChangeView.self, from: creditData)

        XCTAssertEqual(user.username, "leo")
        XCTAssertNil(user.email)
        XCTAssertEqual(user.creditBalance, 42)
        XCTAssertEqual(session.deviceLabel, "iPhone")
        XCTAssertTrue(session.current)
        XCTAssertEqual(credit.balanceAfter, 52)
    }

    private func assertMavioEndpoint<Response>(
        _ endpoint: Endpoint<Response>,
        path expectedPath: String,
        method expectedMethod: HTTPMethod,
        auth expectedAuth: MavioAuthPolicy,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case .mavio(let path, let auth) = endpoint.destination else {
            XCTFail("Expected Mavio destination", file: file, line: line)
            return
        }

        XCTAssertEqual(path.value, expectedPath, file: file, line: line)
        XCTAssertEqual(endpoint.method, expectedMethod, file: file, line: line)
        XCTAssertEqual(auth, expectedAuth, file: file, line: line)
    }

    private func jsonObject(from data: Data) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }
}
```

- [ ] **Step 2: Run package tests to verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests
```

Expected: build fails because `JwtDetail`, `AuthPayload`, `MavioAuthAPI`, `MavioUserAPI`, `MavioVerificationAPI`, and the new view models do not exist.

- [ ] **Step 3: Add SDK models**

Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`:

```swift
import Foundation

public struct JwtDetail: Codable, Equatable, Sendable {
    public let token: String
    public let tokenType: String
    public let expiresAtUnixSeconds: Int64

    public init(token: String, tokenType: String, expiresAtUnixSeconds: Int64) {
        self.token = token
        self.tokenType = tokenType
        self.expiresAtUnixSeconds = expiresAtUnixSeconds
    }

    public var expiresAtDate: Date {
        Date(timeIntervalSince1970: TimeInterval(expiresAtUnixSeconds))
    }

    private enum CodingKeys: String, CodingKey {
        case token
        case tokenType = "token_type"
        case expiresAtUnixSeconds = "expires_at"
    }
}

public enum AuthPayload: Encodable, Equatable, Sendable {
    case emailPassword(email: String, passwordHash: String)
    case emailRegister(email: String, passwordHash: String, code: String, username: String)
    case apple(identityToken: String, username: String?)

    private enum CodingKeys: String, CodingKey {
        case emailPassword = "EmailPassword"
        case emailRegister = "EmailRegister"
        case apple = "Apple"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .emailPassword(let email, let passwordHash):
            try container.encode(
                EmailPasswordPayload(email: email, passwordHash: passwordHash),
                forKey: .emailPassword
            )
        case .emailRegister(let email, let passwordHash, let code, let username):
            try container.encode(
                EmailRegisterPayload(
                    email: email,
                    passwordHash: passwordHash,
                    code: code,
                    username: username
                ),
                forKey: .emailRegister
            )
        case .apple(let identityToken, let username):
            try container.encode(
                AppleAuthPayload(identityToken: identityToken, username: username),
                forKey: .apple
            )
        }
    }
}

public struct EmailPasswordPayload: Codable, Equatable, Sendable {
    public let email: String
    public let passwordHash: String

    public init(email: String, passwordHash: String) {
        self.email = email
        self.passwordHash = passwordHash
    }

    private enum CodingKeys: String, CodingKey {
        case email
        case passwordHash = "password_hash"
    }
}

public struct EmailRegisterPayload: Codable, Equatable, Sendable {
    public let email: String
    public let passwordHash: String
    public let code: String
    public let username: String

    public init(email: String, passwordHash: String, code: String, username: String) {
        self.email = email
        self.passwordHash = passwordHash
        self.code = code
        self.username = username
    }

    private enum CodingKeys: String, CodingKey {
        case email
        case passwordHash = "password_hash"
        case code
        case username
    }
}

public struct AppleAuthPayload: Codable, Equatable, Sendable {
    public let identityToken: String
    public let username: String?

    public init(identityToken: String, username: String?) {
        self.identityToken = identityToken
        self.username = username
    }

    private enum CodingKeys: String, CodingKey {
        case identityToken = "identity_token"
        case username
    }
}

public struct UpdateProfilePayload: Codable, Equatable, Sendable {
    public let username: String

    public init(username: String) {
        self.username = username
    }
}

public struct ChangeEmailPayload: Codable, Equatable, Sendable {
    public let email: String
    public let code: String

    public init(email: String, code: String) {
        self.email = email
        self.code = code
    }
}

public struct BindEmailPayload: Codable, Equatable, Sendable {
    public let email: String
    public let passwordHash: String
    public let code: String

    public init(email: String, passwordHash: String, code: String) {
        self.email = email
        self.passwordHash = passwordHash
        self.code = code
    }

    private enum CodingKeys: String, CodingKey {
        case email
        case passwordHash = "password_hash"
        case code
    }
}

public struct ChangePasswordPayload: Codable, Equatable, Sendable {
    public let oldPasswordHash: String
    public let newPasswordHash: String

    public init(oldPasswordHash: String, newPasswordHash: String) {
        self.oldPasswordHash = oldPasswordHash
        self.newPasswordHash = newPasswordHash
    }

    private enum CodingKeys: String, CodingKey {
        case oldPasswordHash = "old_password_hash"
        case newPasswordHash = "new_password_hash"
    }
}

public struct RequestCodePayload: Codable, Equatable, Sendable {
    public let email: String
    public let purpose: CodePurpose

    public init(email: String, purpose: CodePurpose) {
        self.email = email
        self.purpose = purpose
    }
}

public enum CodePurpose: String, Codable, Equatable, Sendable {
    case register = "Register"
    case changeEmail = "ChangeEmail"
}

public struct SessionView: Codable, Equatable, Sendable {
    public let id: String
    public let deviceLabel: String
    public let createdAt: String
    public let lastSeenAt: String
    public let current: Bool

    public init(id: String, deviceLabel: String, createdAt: String, lastSeenAt: String, current: Bool) {
        self.id = id
        self.deviceLabel = deviceLabel
        self.createdAt = createdAt
        self.lastSeenAt = lastSeenAt
        self.current = current
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case deviceLabel = "device_label"
        case createdAt = "created_at"
        case lastSeenAt = "last_seen_at"
        case current
    }
}

public struct UserView: Codable, Equatable, Sendable {
    public let id: String
    public let username: String
    public let email: String?
    public let appleLinked: Bool
    public let hasPassword: Bool
    public let creditBalance: Int64
    public let createdAt: String
    public let updatedAt: String

    public init(
        id: String,
        username: String,
        email: String?,
        appleLinked: Bool,
        hasPassword: Bool,
        creditBalance: Int64,
        createdAt: String,
        updatedAt: String
    ) {
        self.id = id
        self.username = username
        self.email = email
        self.appleLinked = appleLinked
        self.hasPassword = hasPassword
        self.creditBalance = creditBalance
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case username
        case email
        case appleLinked = "apple_linked"
        case hasPassword = "has_password"
        case creditBalance = "credit_balance"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

public struct CreditChangeView: Codable, Equatable, Sendable {
    public let id: String
    public let delta: Int64
    public let reason: String
    public let balanceAfter: Int64
    public let createdAt: String

    public init(id: String, delta: Int64, reason: String, balanceAfter: Int64, createdAt: String) {
        self.id = id
        self.delta = delta
        self.reason = reason
        self.balanceAfter = balanceAfter
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case delta
        case reason
        case balanceAfter = "balance_after"
        case createdAt = "created_at"
    }
}
```

- [ ] **Step 4: Add fixed core paths**

In `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`, replace `MavioCorePath` with:

```swift
public enum MavioCorePath: String, MavioPathConvertible {
    case sessions = "/sessions"
    case currentSession = "/sessions/current"
    case refreshToken = "/sessions/current/refresh"
    case currentUser = "/users/me"
    case currentUserCredits = "/users/me/credits"
    case currentUserEmail = "/users/me/email"
    case currentUserEmailBind = "/users/me/email/bind"
    case currentUserPassword = "/users/me/password"
    case verifications = "/verifications"

    public var mavioPathValue: String {
        rawValue
    }
}
```

- [ ] **Step 5: Add session endpoint factories**

Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift`:

```swift
import Foundation

public enum MavioAuthAPI {
    public static func signIn(_ payload: AuthPayload) -> Endpoint<JwtDetail> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.sessions.mavioPath, auth: .none),
            method: .post,
            task: .body(.json(payload)),
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func listSessions() -> Endpoint<[SessionView]> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.sessions.mavioPath, auth: .refreshable),
            method: .get,
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func signOut() -> Endpoint<EmptyResponse> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentSession.mavioPath, auth: .refreshable),
            method: .delete,
            cachePolicy: .noStore,
            responseDecoder: .empty
        )
    }

    public static func refreshSession() -> Endpoint<JwtDetail> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.refreshToken.mavioPath, auth: .noRefresh),
            method: .post,
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func revokeSession(id: String) throws -> Endpoint<EmptyResponse> {
        Endpoint(
            destination: .mavio(path: try MavioPath.dynamic("/sessions/\(id)"), auth: .refreshable),
            method: .delete,
            cachePolicy: .noStore,
            responseDecoder: .empty
        )
    }
}
```

- [ ] **Step 6: Add user endpoint factories**

Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`:

```swift
import Foundation

public enum MavioUserAPI {
    public static func me() -> Endpoint<UserView> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
            method: .get,
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func updateProfile(username: String) -> Endpoint<UserView> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
            method: .patch,
            task: .body(.json(UpdateProfilePayload(username: username))),
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func deleteAccount() -> Endpoint<EmptyResponse> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
            method: .delete,
            cachePolicy: .noStore,
            responseDecoder: .empty
        )
    }

    public static func listCredits() -> Endpoint<[CreditChangeView]> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUserCredits.mavioPath, auth: .refreshable),
            method: .get,
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func changeEmail(email: String, code: String) -> Endpoint<UserView> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUserEmail.mavioPath, auth: .refreshable),
            method: .put,
            task: .body(.json(ChangeEmailPayload(email: email, code: code))),
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func bindEmail(email: String, passwordHash: String, code: String) -> Endpoint<UserView> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUserEmailBind.mavioPath, auth: .refreshable),
            method: .post,
            task: .body(.json(BindEmailPayload(email: email, passwordHash: passwordHash, code: code))),
            cachePolicy: .noStore,
            responseDecoder: .json()
        )
    }

    public static func changePassword(oldPasswordHash: String, newPasswordHash: String) -> Endpoint<EmptyResponse> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.currentUserPassword.mavioPath, auth: .refreshable),
            method: .put,
            task: .body(.json(ChangePasswordPayload(
                oldPasswordHash: oldPasswordHash,
                newPasswordHash: newPasswordHash
            ))),
            cachePolicy: .noStore,
            responseDecoder: .empty
        )
    }
}
```

- [ ] **Step 7: Add verification endpoint factories**

Create `Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift`:

```swift
import Foundation

public enum MavioVerificationAPI {
    public static func requestCode(email: String, purpose: CodePurpose) -> Endpoint<EmptyResponse> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.verifications.mavioPath, auth: .none),
            method: .post,
            task: .body(.json(RequestCodePayload(email: email, purpose: purpose))),
            cachePolicy: .noStore,
            responseDecoder: .empty
        )
    }
}
```

- [ ] **Step 8: Run SDK tests to verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests
```

Expected: all `MavioBackendAPITests` pass.

- [ ] **Step 9: Commit task 1 when staging is cleanly attributable**

Run:

```bash
git -C Packages/MavioNetwork status --short
git -C Packages/MavioNetwork add Sources/MavioNetwork/MavioAPIModels.swift Sources/MavioNetwork/MavioAuthAPI.swift Sources/MavioNetwork/MavioUserAPI.swift Sources/MavioNetwork/MavioVerificationAPI.swift Sources/MavioNetwork/Core/NetworkDestination.swift Tests/MavioNetworkTests/MavioBackendAPITests.swift
git -C Packages/MavioNetwork diff --cached --check
git -C Packages/MavioNetwork commit -m "feat: add mavio backend sdk endpoints"
```

Expected: commit succeeds only if the staged diff contains this task's changes. If `NetworkDestination.swift` contains pre-existing unrelated edits, do not commit; leave changes unstaged and report mixed ownership.

---

### Task 2: Replace Mavio Client Headers With The Documented Header Contract

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/DeviceInfoProviding.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [ ] **Step 1: Write failing header contract tests**

In `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`, replace `testMavioRefreshableEndpointIncludesClientHeadersAndAuthorization` with:

```swift
func testMavioRefreshableEndpointIncludesDocumentedClientHeadersAndAuthorization() async throws {
    let client = makeClient(token: "secret-token")
    let endpoint = Endpoint<SampleResponse>(
        destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
        method: .get,
        queryItems: [URLQueryItem(name: "expand", value: "profile+settings")],
        responseDecoder: .json()
    )

    let request = try await client.prepare(
        endpoint,
        authorizationTokenOverride: "secret-token"
    ).urlRequest

    XCTAssertEqual(request.url?.absoluteString, "https://api.mavio.test/users/me?expand=profile%2Bsettings")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Code"), "com.mavio.test")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Version"), "1.0")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Platform"), "iPhone")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Platform-Version"), "17.0")
    XCTAssertNotNil(request.value(forHTTPHeaderField: "X-App-Time"))
    XCTAssertNil(request.value(forHTTPHeaderField: "X-App-Id"))
    XCTAssertNil(request.value(forHTTPHeaderField: "X-OS-Name"))
    XCTAssertNil(request.value(forHTTPHeaderField: "X-OS-Version"))
    XCTAssertNil(request.value(forHTTPHeaderField: "X-Device-Model"))
}
```

Replace `testClientTimeHeaderRemainsISO8601Parseable` with:

```swift
func testAppTimeHeaderRemainsISO8601Parseable() async throws {
    let client = makeClient(token: nil)
    let endpoint = Endpoint<EmptyResponse>(
        destination: .mavio(path: try MavioPath.dynamic("/status"), auth: .none),
        method: .get,
        responseDecoder: .empty
    )

    let request = try await client.prepare(endpoint).urlRequest
    let appTime = try XCTUnwrap(request.value(forHTTPHeaderField: "X-App-Time"))

    XCTAssertNotNil(ISO8601DateFormatter().date(from: appTime))
    XCTAssertNil(request.value(forHTTPHeaderField: "X-Client-Time"))
}
```

- [ ] **Step 2: Update package test device provider construction**

In `EndpointPreparationTests.makeClient`, change `StaticDeviceInfoProvider` construction to:

```swift
deviceInfo: StaticDeviceInfoProvider(
    appCode: "com.mavio.test",
    appVersion: "1.0",
    appPlatform: "iPhone",
    appPlatformVersion: "17.0"
),
```

Use this same initializer shape in `NetworkPipelineTests.swift` and `EndpointAuthPolicyTests.swift`.

- [ ] **Step 3: Run selected package tests to verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointPreparationTests/testMavioRefreshableEndpointIncludesDocumentedClientHeadersAndAuthorization|EndpointPreparationTests/testAppTimeHeaderRemainsISO8601Parseable'
```

Expected: build fails because `StaticDeviceInfoProvider` still has old property names or tests fail because old headers are still emitted.

- [ ] **Step 4: Replace `DeviceInfoProviding` with documented fields**

Replace `Packages/MavioNetwork/Sources/MavioNetwork/Support/DeviceInfoProviding.swift` with:

```swift
//  DeviceInfoProviding.swift
//  Copyright (c) 2025 李佳楠. All rights reserved.
//

/// App and platform information sent with Mavio-owned API requests.
public protocol DeviceInfoProviding: Sendable {
    var appCode: String { get }
    var appVersion: String { get }
    var appPlatform: String { get }
    var appPlatformVersion: String { get }
}

public struct StaticDeviceInfoProvider: DeviceInfoProviding {
    public let appCode: String
    public let appVersion: String
    public let appPlatform: String
    public let appPlatformVersion: String

    public init(
        appCode: String,
        appVersion: String,
        appPlatform: String,
        appPlatformVersion: String
    ) {
        self.appCode = appCode
        self.appVersion = appVersion
        self.appPlatform = appPlatform
        self.appPlatformVersion = appPlatformVersion
    }
}
```

- [ ] **Step 5: Emit only documented headers in request preparation**

In `EndpointRequestPreparer.mavioClientHeaders()`, replace the returned dictionary with:

```swift
[
    "X-App-Code": deviceInfo.appCode,
    "X-App-Version": deviceInfo.appVersion,
    "X-App-Platform": deviceInfo.appPlatform,
    "X-App-Platform-Version": deviceInfo.appPlatformVersion,
    "X-App-Time": Date().formatted(.iso8601)
]
```

In `mavioManagedHeaderNames`, remove old names and include the new managed names:

```swift
"x-app-code",
"x-app-version",
"x-app-platform",
"x-app-platform-version",
"x-app-time"
```

Ensure these old names are absent from `mavioManagedHeaderNames` and from `mavioClientHeaders()`:

```swift
"x-client-time"
"x-app-id"
"x-os-name"
"x-os-version"
"x-device-model"
```

- [ ] **Step 6: Run selected package tests to verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointPreparationTests/testMavioRefreshableEndpointIncludesDocumentedClientHeadersAndAuthorization|EndpointPreparationTests/testAppTimeHeaderRemainsISO8601Parseable|MavioBackendAPITests'
```

Expected: selected tests pass.

- [ ] **Step 7: Commit task 2 when staging is cleanly attributable**

Run:

```bash
git -C Packages/MavioNetwork status --short
git -C Packages/MavioNetwork add Sources/MavioNetwork/Support/DeviceInfoProviding.swift Sources/MavioNetwork/Core/EndpointRequestPreparer.swift Tests/MavioNetworkTests/EndpointPreparationTests.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
git -C Packages/MavioNetwork diff --cached --check
git -C Packages/MavioNetwork commit -m "feat: send documented mavio client headers"
```

Expected: commit succeeds only if staged hunks are this task's changes. If any listed test file includes unrelated pre-existing edits, do not commit and report the overlap.

---

### Task 3: Wire App Refresh Through `JwtDetail` And Current Bearer Token

**Files:**
- Modify: `Mavio/Networking/AppDeviceInfoProvider.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing App device info test**

In `MavioTests/NetworkWiringTests.swift`, replace `testAppDeviceInfoProviderCapturesImmutableDeviceValues` with:

```swift
func testAppDeviceInfoProviderCapturesDocumentedImmutableDeviceValues() throws {
    let source = try appDeviceInfoProviderSource()
    let defaultProvider = AppDeviceInfoProvider()

    XCTAssertTrue(source.matches(#"let\s+appCode\s*:\s*String"#))
    XCTAssertTrue(source.matches(#"let\s+appVersion\s*:\s*String"#))
    XCTAssertTrue(source.matches(#"let\s+appPlatform\s*:\s*String"#))
    XCTAssertTrue(source.matches(#"let\s+appPlatformVersion\s*:\s*String"#))
    XCTAssertFalse(defaultProvider.appCode.isEmpty)
    XCTAssertFalse(defaultProvider.appVersion.isEmpty)
    XCTAssertFalse(defaultProvider.appPlatform.isEmpty)
    XCTAssertFalse(defaultProvider.appPlatformVersion.isEmpty)
    XCTAssertFalse(source.contains("UIDevice.current"))
    XCTAssertFalse(source.contains("@MainActor"))
    XCTAssertFalse(source.contains("appId"))
    XCTAssertFalse(source.contains("osName"))
    XCTAssertFalse(source.contains("osVersion"))
    XCTAssertFalse(source.contains("deviceModel"))
}
```

- [ ] **Step 2: Write failing refresh wiring tests**

In `testFactoryProducedClientRefreshUsesFactoryDependencies`, change the expected loaded URL to:

```swift
XCTAssertEqual(FactoryRefreshURLProtocol.state.loadedURLs.map(\.absoluteString), [
    "https://refresh.custom.test/api/sessions/current/refresh"
])
XCTAssertEqual(FactoryRefreshURLProtocol.state.authorizationHeaders, [
    "Bearer expired-token"
])
```

In `testTokenRefreshEndpointUsesCoreBackendPathAndNoAuth`, rename it to `testTokenRefreshEndpointUsesSDKRefreshPathAndNoRecursiveRefresh` and assert:

```swift
let endpoint = MavioAuthAPI.refreshSession()

guard case .mavio(let path, let auth) = endpoint.destination else {
    XCTFail("Token refresh must use a Mavio destination")
    return
}

XCTAssertEqual(path.value, "/sessions/current/refresh")
XCTAssertEqual(auth, .noRefresh)
XCTAssertEqual(endpoint.method, .post)
```

Update `FactoryRefreshURLProtocol` state to record Authorization headers. In its request handler, append:

```swift
authorizationHeaders.append(request.value(forHTTPHeaderField: "Authorization"))
```

with storage typed as `[String?]`.

- [ ] **Step 3: Update App test `StaticDeviceInfoProvider` construction**

In `MavioTests/NetworkWiringTests.swift`, replace every `StaticDeviceInfoProvider(appId:appVersion:osName:osVersion:deviceModel:)` call with:

```swift
StaticDeviceInfoProvider(
    appCode: "com.mavio.test",
    appVersion: "1.0",
    appPlatform: "iPhone",
    appPlatformVersion: "26.0"
)
```

Use the same values in helper `makeClient(managedSession:)`.

- [ ] **Step 4: Run selected App tests to verify RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppDeviceInfoProviderCapturesDocumentedImmutableDeviceValues -only-testing:MavioTests/NetworkWiringTests/testFactoryProducedClientRefreshUsesFactoryDependencies -only-testing:MavioTests/NetworkWiringTests/testTokenRefreshEndpointUsesSDKRefreshPathAndNoRecursiveRefresh
```

Expected: build fails until App provider fields, refresh endpoint, and refresh auth wiring are updated.

- [ ] **Step 5: Update `AppDeviceInfoProvider`**

Replace `Mavio/Networking/AppDeviceInfoProvider.swift` with:

```swift
import Foundation
import MavioNetwork
import Darwin

struct AppDeviceInfoProvider: MavioNetwork.DeviceInfoProviding {
    let appCode: String
    let appVersion: String
    let appPlatform: String
    let appPlatformVersion: String

    init() {
        self.init(bundle: .main)
    }

    init(bundle: Bundle) {
        let machine = Self.machineIdentifier()
        self.init(
            appCode: bundle.bundleIdentifier ?? "com.mavio.tennis",
            appVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
            appPlatform: Self.platformName(from: machine),
            appPlatformVersion: Self.operatingSystemVersionString()
        )
    }

    init(
        appCode: String,
        appVersion: String,
        appPlatform: String,
        appPlatformVersion: String
    ) {
        self.appCode = appCode
        self.appVersion = appVersion
        self.appPlatform = appPlatform
        self.appPlatformVersion = appPlatformVersion
    }

    private static func operatingSystemVersionString() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    private static func platformName(from machineIdentifier: String) -> String {
        if machineIdentifier.hasPrefix("iPad") {
            return "iPad"
        }

        if machineIdentifier.hasPrefix("iPhone") {
            return "iPhone"
        }

        if machineIdentifier.hasPrefix("iPod") {
            return "iPod"
        }

        return "iOS"
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineByteCount = MemoryLayout.size(ofValue: systemInfo.machine)

        return withUnsafePointer(to: &systemInfo.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: machineByteCount) {
                String(cString: $0)
            }
        }
    }
}
```

- [ ] **Step 6: Update refresh coordinator to load `JwtDetail`**

In `Mavio/Networking/AppAuthSessionCoordinator.swift`, change:

```swift
private let refreshTokenLoader: @Sendable () async throws -> Token
```

to:

```swift
private let refreshTokenLoader: @Sendable () async throws -> JwtDetail
```

Change the initializer parameter the same way.

In `loadRefreshedSession()`, replace token loading with:

```swift
let jwt = try await refreshTokenLoader()
let token = Token(token: jwt.token, expiresAt: jwt.expiresAtDate)
try Task.checkCancellation()
let refreshID = stageLoadedSession(token)
return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
```

Remove `TokenRefreshEndpoint` entirely, because refresh now uses `MavioAuthAPI.refreshSession()`.

- [ ] **Step 7: Update `MavioAPIClient.Dependencies` refresh client wiring**

In `Mavio/Networking/NetworkClient.swift`, replace `makeAppAuthSessionCoordinator(environment:deviceInfoProvider:logger:managedSession:)` with a version that lets the refresh request use the same coordinator for current-token access:

```swift
private static func makeAppAuthSessionCoordinator(
    environment: MavioNetwork.NetworkEnvironment,
    deviceInfoProvider: any MavioNetwork.DeviceInfoProviding,
    logger: any MavioNetwork.NetworkLogging,
    managedSession: ManagedURLSession
) -> AppAuthSessionCoordinator {
    let refreshClientBox = RefreshClientBox()
    let coordinator = AppAuthSessionCoordinator {
        guard let refreshClient = refreshClientBox.client else {
            throw NetworkError.invalidRequest(reason: "Refresh client is not configured.")
        }

        return try await refreshClient.send(MavioAuthAPI.refreshSession())
    }

    refreshClientBox.client = MavioNetwork.NetworkClient(
        environment: environment,
        authSession: coordinator,
        deviceInfo: deviceInfoProvider,
        logger: logger,
        managedSession: managedSession
    )

    return coordinator
}
```

Add this helper in the same file:

```swift
private final class RefreshClientBox: @unchecked Sendable {
    var client: MavioNetwork.NetworkClient?
}
```

The box is assigned before the coordinator is returned. The refresh endpoint uses `.noRefresh`, so the pipeline asks the coordinator only for the current token and does not start another refresh flight.

- [ ] **Step 8: Update refresh URLProtocol fixture**

In `MavioTests/NetworkWiringTests.swift`, update `FactoryRefreshURLProtocol` success response body to backend `JwtDetail` shape:

```swift
let body = #"{"token":"factory-refresh-token","token_type":"Bearer","expires_at":4102444800}"#.data(using: .utf8)!
```

Ensure the fixture returns status 200 and `Content-Type: application/json`.

- [ ] **Step 9: Run selected App tests to verify GREEN**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppDeviceInfoProviderCapturesDocumentedImmutableDeviceValues -only-testing:MavioTests/NetworkWiringTests/testFactoryProducedClientRefreshUsesFactoryDependencies -only-testing:MavioTests/NetworkWiringTests/testTokenRefreshEndpointUsesSDKRefreshPathAndNoRecursiveRefresh
```

Expected: selected tests pass.

- [ ] **Step 10: Commit task 3 when staging is cleanly attributable**

Run:

```bash
git status --short
git add Mavio/Networking/AppDeviceInfoProvider.swift Mavio/Networking/AppAuthSessionCoordinator.swift Mavio/Networking/NetworkClient.swift MavioTests/NetworkWiringTests.swift
git diff --cached --check
git commit -m "feat: wire mavio jwt refresh"
```

Expected: commit succeeds only if staged hunks are this task's changes.

---

### Task 4: Sweep Old Contracts And Run Full Verification

**Files:**
- Modify package and App tests only where search finds stale old contract references.
- Modify docs only if a test command or implementation note changed materially from this plan.

- [ ] **Step 1: Search for old header and refresh contracts**

Run:

```bash
rg -n "X-Client-Time|X-App-Id|X-OS-Name|X-OS-Version|X-Device-Model|appId|osName|osVersion|deviceModel|/users/me/\\.refresh-token|TokenRefreshEndpoint" Packages/MavioNetwork/Sources Packages/MavioNetwork/Tests Mavio MavioTests
```

Expected: no production references to old header names, old device-info property names, old refresh path, or `TokenRefreshEndpoint`. Test references may remain only if asserting absence of old headers.

- [ ] **Step 2: Fix stale references found by the search**

For each stale production reference:

- Replace old device-info property names with `appCode`, `appVersion`, `appPlatform`, and `appPlatformVersion`.
- Replace old refresh endpoint usage with `MavioAuthAPI.refreshSession()`.
- Replace old refresh path expectations with `/sessions/current/refresh`.
- Delete old header expectations unless the test asserts those headers are absent.

Run the search command again. Expected: same result as Step 1 expected.

- [ ] **Step 3: Run package test suite**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: package tests pass.

- [ ] **Step 4: Run App network wiring tests**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: App network wiring tests pass.

- [ ] **Step 5: Optional manual backend smoke check**

Run:

```bash
curl -sS -i 'http://testing.api.mavio.ai:9000/users/me' | sed -n '1,20p'
curl -sS -i -X POST 'http://testing.api.mavio.ai:9000/sessions/current/refresh' | sed -n '1,20p'
```

Expected: both commands reach the backend and return HTTP 401 without transport failure. Do not add these checks to automated tests.

- [ ] **Step 6: Final diff review**

Run:

```bash
git status --short
git -C Packages/MavioNetwork status --short
git diff --stat
git -C Packages/MavioNetwork diff --stat
```

Expected: changed files match this plan plus any pre-existing package changes explicitly reported as pre-existing. No generated artifacts, DerivedData, or unrelated docs are staged.

- [ ] **Step 7: Commit final sweep when staging is cleanly attributable**

If Task 4 changed files after earlier commits, run:

```bash
git add Mavio MavioTests
git diff --cached --check
git commit -m "test: verify mavio backend sdk adaptation"
```

For package-only sweep changes, use:

```bash
git -C Packages/MavioNetwork add Sources Tests
git -C Packages/MavioNetwork diff --cached --check
git -C Packages/MavioNetwork commit -m "test: verify mavio backend sdk adaptation"
```

Expected: commit succeeds only for attributable sweep changes. If no sweep changes were needed, do not create an empty commit.

---

## Plan Self-Review

- Spec coverage: SDK ownership, Bearer-only auth, `/sessions/current/refresh`, new headers, App token conversion boundary, no cookie support, no code generation, no automated real-backend tests, and dirty-worktree handling are each covered by tasks.
- Open wording scan: no task uses deferred implementation language or unspecified tests.
- Type consistency: SDK names are consistent across tasks: `JwtDetail`, `AuthPayload`, `MavioAuthAPI`, `MavioUserAPI`, `MavioVerificationAPI`, `CodePurpose`, `SessionView`, `UserView`, and `CreditChangeView`.
- Risk note: Task 3 is the integration-heavy task because refresh now requires the current Bearer token. The `RefreshClientBox` wiring keeps `.noRefresh` current-token access while avoiding a recursive refresh flight.
