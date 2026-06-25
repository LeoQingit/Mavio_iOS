# Real Backend Lifecycle Testing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build opt-in real backend lifecycle tests for the Mavio iOS networking stack, with App XCTest as the primary path and a Swift CLI smoke tool as the fast diagnosis path.

**Architecture:** The XCTest target owns the App-wiring real backend lifecycle test and uses `MavioAPIClient.Dependencies` plus a test auth session to drive the real `MavioNetwork` pipeline. A standalone SwiftPM CLI under `Tools/MavioBackendSmoke` runs the same lifecycle without Simulator dependency. A shell runner discovers or creates a concrete Simulator destination and runs only the opt-in real backend test.

**Tech Stack:** Swift, XCTest, SwiftPM executable package, `MavioNetwork`, Xcode `xcodebuild`, `xcrun simctl`, Bash.

---

## File Structure

- Create `MavioTests/RealBackendLifecycleTests.swift`
  - Holds the opt-in XCTest, disposable account generation, mutable Bearer auth session, backend diagnostics, and full account lifecycle.
- Create `Tools/MavioBackendSmoke/Package.swift`
  - Defines a standalone executable package depending on local `../../Packages/MavioNetwork`.
- Create `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
  - Runs the real backend lifecycle from the command line with compact progress output.
- Create `Scripts/run-real-backend-tests.sh`
  - Selects or creates a concrete Simulator destination and runs only `MavioTests/RealBackendLifecycleTests`.
- Modify no production code unless a compile error proves a missing internal test seam.

## Task 1: Opt-In Real Backend XCTest

**Files:**
- Create: `MavioTests/RealBackendLifecycleTests.swift`
- Reference: `Mavio/Networking/NetworkClient.swift`
- Reference: `Mavio/Networking/AppDeviceInfoProvider.swift`
- Reference: `Mavio/Networking/AppNetworkEnvironmentProvider.swift`

- [ ] **Step 1: Create the skipped test shell**

Create `MavioTests/RealBackendLifecycleTests.swift` with this initial content:

```swift
import CryptoKit
import Foundation
@_spi(AuthSessionRefreshLoading) @testable import MavioNetwork
@testable import Mavio
import XCTest

final class RealBackendLifecycleTests: XCTestCase {
    func testRealBackendEmailAccountLifecycle() async throws {
        let configuration = try RealBackendConfiguration.loadOrSkip()

        XCTAssertEqual(configuration.verificationCode, "037941")
    }
}

private struct RealBackendConfiguration {
    let baseURL: URL
    let verificationCode: String

    static func loadOrSkip(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> RealBackendConfiguration {
        guard environment["MAVIO_REAL_BACKEND_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_REAL_BACKEND_TESTS=1 to run destructive real backend lifecycle tests.")
        }

        let verificationCode = environment["MAVIO_TEST_VERIFICATION_CODE"] ?? "037941"
        let baseURLString = environment["MAVIO_TEST_BASE_URL"] ?? "http://testing.api.mavio.ai:9000"
        guard let baseURL = URL(string: baseURLString) else {
            XCTFail("Invalid MAVIO_TEST_BASE_URL: \(baseURLString)")
            throw NetworkError.invalidURL
        }

        return RealBackendConfiguration(
            baseURL: baseURL,
            verificationCode: verificationCode
        )
    }
}
```

- [ ] **Step 2: Run the test without opt-in and verify it skips**

Run:

```bash
xcodebuild build-for-testing \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
```

Expected: `** TEST BUILD SUCCEEDED **`.

Do not run `test-without-building` from this task with a generic destination. Task 3 creates the dedicated concrete-destination runner that verifies the skipped state and the real opt-in execution.

- [ ] **Step 3: Add lifecycle helpers**

Extend `MavioTests/RealBackendLifecycleTests.swift` below `RealBackendConfiguration` with these helpers:

```swift
private struct DisposableAccount: Sendable {
    let email: String
    let initialUsername: String
    let updatedUsername: String
    let initialPasswordHash: String
    let updatedPasswordHash: String

    static func make(now: Date = Date(), uuid: UUID = UUID()) -> DisposableAccount {
        let timestamp = Int(now.timeIntervalSince1970)
        let suffix = uuid.uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(8)
        let token = "\(timestamp)\(suffix)"
        return DisposableAccount(
            email: "mavio-e2e-\(token)@example.com",
            initialUsername: "e2e_\(suffix)",
            updatedUsername: "e2e2_\(suffix)",
            initialPasswordHash: Self.sha256Hex("mavio-initial-\(token)"),
            updatedPasswordHash: Self.sha256Hex("mavio-updated-\(token)")
        )
    }

    private static func sha256Hex(_ value: String) -> String {
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

private actor MutableBearerAuthSession:
    AuthSessionRefreshing,
    AuthSessionCurrentAccessTokenProviding {
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func update(token: String) {
        self.token = token
    }

    func clear() {
        token = nil
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await currentAccessTokenContext().token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let token, !token.isEmpty else {
            throw NetworkError.invalidRequest(reason: "Real backend test token is missing.")
        }

        return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
    }

    func handleRefreshFailure() async {
        clear()
    }
}

private struct RealBackendStaticEnvironmentProvider: NetworkEnvironmentProviding {
    let environment: NetworkEnvironment
}

private struct LifecycleContext: Sendable {
    let account: DisposableAccount
    let authSession: MutableBearerAuthSession
    let client: MavioNetwork.NetworkClient
}

private func makeLifecycleContext(
    configuration: RealBackendConfiguration,
    account: DisposableAccount = .make()
) throws -> LifecycleContext {
    let environment = try NetworkEnvironment(
        baseURL: configuration.baseURL,
        isDebug: configuration.baseURL.scheme?.lowercased() == "http"
    )
    let authSession = MutableBearerAuthSession()
    let dependencies = MavioAPIClient.Dependencies(
        environmentProvider: RealBackendStaticEnvironmentProvider(environment: environment),
        deviceInfoProvider: AppDeviceInfoProvider(),
        authSession: authSession,
        logger: NoopNetworkLogger(),
        sessionConfiguration: .ephemeral
    )

    return LifecycleContext(
        account: account,
        authSession: authSession,
        client: MavioAPIClient.makeClient(dependencies: dependencies)
    )
}

private func assertFutureJwt(
    _ jwt: JwtDetail,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertFalse(jwt.token.isEmpty, file: file, line: line)
    XCTAssertEqual(jwt.tokenType.lowercased(), "bearer", file: file, line: line)
    XCTAssertGreaterThan(jwt.expiresAtUnixSeconds, Int64(Date().timeIntervalSince1970), file: file, line: line)
}

private func assertBackendUnauthorized(
    _ error: Error,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    switch error {
    case NetworkError.unauthorized:
        return
    case NetworkError.backend(let backend, let statusCode, _):
        XCTAssertEqual(statusCode, 401, file: file, line: line)
        XCTAssertEqual(backend.code, "Unauthorized", file: file, line: line)
    default:
        XCTFail("Expected unauthorized backend error, got \(error)", file: file, line: line)
    }
}

private func describeBackendFailure(_ error: Error) -> String {
    switch error {
    case NetworkError.backend(let backend, let statusCode, _):
        return "status=\(statusCode) code=\(backend.code) msg=\(backend.msg)"
    case NetworkError.unauthorized(let backend, _):
        return "status=401 code=\(backend?.code ?? "Unauthorized") msg=\(backend?.msg ?? "unauthorized")"
    default:
        return "\(error)"
    }
}
```

- [ ] **Step 4: Run build-for-testing and fix helper compile errors**

Run:

```bash
xcodebuild build-for-testing \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
```

Expected: compile fails if any helper references are wrong, or succeeds if signatures match. If it fails, adjust the helper signatures to match current source before adding lifecycle logic.

- [ ] **Step 5: Add the full lifecycle test body**

Replace the body of `testRealBackendEmailAccountLifecycle` with:

```swift
func testRealBackendEmailAccountLifecycle() async throws {
    let configuration = try RealBackendConfiguration.loadOrSkip()
    let context = try makeLifecycleContext(configuration: configuration)
    let account = context.account
    var cleanupToken: String?
    var lastStep = "created context"

    func record(_ step: String) {
        lastStep = step
        print("[real-backend] \(step) email=\(account.email) username=\(account.initialUsername)")
    }

    func cleanupIfNeeded(reason: String) async {
        guard let cleanupToken else {
            return
        }

        await context.authSession.update(token: cleanupToken)
        do {
            _ = try await context.client.send(MavioUserAPI.deleteAccount())
            print("[real-backend] cleanup deleted disposable account email=\(account.email) reason=\(reason)")
        } catch {
            print("[real-backend] cleanup failed email=\(account.email) lastStep=\(lastStep) reason=\(reason) error=\(describeBackendFailure(error))")
        }
    }

    do {
        record("1/14 request register verification code")
        _ = try await context.client.send(
            MavioVerificationAPI.requestCode(email: account.email, purpose: .register)
        )

        record("2/14 register disposable account")
        let registeredJwt = try await context.client.send(
            MavioAuthAPI.signIn(.emailRegister(
                email: account.email,
                passwordHash: account.initialPasswordHash,
                code: configuration.verificationCode,
                username: account.initialUsername
            ))
        )
        assertFutureJwt(registeredJwt)
        cleanupToken = registeredJwt.token
        await context.authSession.update(token: registeredJwt.token)

        record("3/14 fetch current user")
        let registeredUser = try await context.client.send(MavioUserAPI.me())
        XCTAssertEqual(registeredUser.email, account.email)
        XCTAssertEqual(registeredUser.username, account.initialUsername)
        XCTAssertTrue(registeredUser.hasPassword)
        XCTAssertFalse(registeredUser.id.isEmpty)

        record("4/14 refresh session")
        let refreshedJwt = try await context.client.send(MavioAuthAPI.refreshSession())
        assertFutureJwt(refreshedJwt)
        cleanupToken = refreshedJwt.token
        await context.authSession.update(token: refreshedJwt.token)

        record("5/14 fetch user with refreshed token")
        let refreshedUser = try await context.client.send(MavioUserAPI.me())
        XCTAssertEqual(refreshedUser.id, registeredUser.id)
        XCTAssertEqual(refreshedUser.email, account.email)

        record("6/14 list sessions")
        let sessions = try await context.client.send(MavioAuthAPI.listSessions())
        XCTAssertFalse(sessions.isEmpty)
        XCTAssertTrue(sessions.contains { $0.current })

        record("7/14 list credits")
        _ = try await context.client.send(MavioUserAPI.listCredits())

        record("8/14 update username")
        let updatedUser = try await context.client.send(
            MavioUserAPI.updateProfile(username: account.updatedUsername)
        )
        XCTAssertEqual(updatedUser.username, account.updatedUsername)
        XCTAssertEqual(updatedUser.email, account.email)

        record("9/14 change password")
        _ = try await context.client.send(
            MavioUserAPI.changePassword(
                oldPasswordHash: account.initialPasswordHash,
                newPasswordHash: account.updatedPasswordHash
            )
        )

        record("10/14 old token no longer authorizes user fetch")
        do {
            _ = try await context.client.send(MavioUserAPI.me())
            XCTFail("Expected old token to fail after password change.")
        } catch {
            assertBackendUnauthorized(error)
        }

        record("11/14 login with new password")
        let newPasswordJwt = try await context.client.send(
            MavioAuthAPI.signIn(.emailPassword(
                email: account.email,
                passwordHash: account.updatedPasswordHash
            ))
        )
        assertFutureJwt(newPasswordJwt)
        cleanupToken = newPasswordJwt.token
        await context.authSession.update(token: newPasswordJwt.token)

        record("12/14 delete account")
        _ = try await context.client.send(MavioUserAPI.deleteAccount())
        cleanupToken = nil

        record("13/14 deleted token no longer authorizes user fetch")
        await context.authSession.update(token: newPasswordJwt.token)
        do {
            _ = try await context.client.send(MavioUserAPI.me())
            XCTFail("Expected deleted account token to fail.")
        } catch {
            assertBackendUnauthorized(error)
        }

        record("14/14 lifecycle complete")
    } catch {
        await cleanupIfNeeded(reason: "failure")
        XCTFail("Real backend lifecycle failed at \(lastStep), email=\(account.email), initialUsername=\(account.initialUsername), updatedUsername=\(account.updatedUsername), error=\(describeBackendFailure(error))")
    }
}
```

- [ ] **Step 6: Verify XCTest build**

Run:

```bash
xcodebuild build-for-testing \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 7: Commit XCTest shell and lifecycle**

Run:

```bash
git add MavioTests/RealBackendLifecycleTests.swift
git commit -m "test: add opt-in real backend lifecycle test"
```

Expected: commit succeeds. Do not stage `docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md`.

## Task 2: Swift CLI Smoke Tool

**Files:**
- Create: `Tools/MavioBackendSmoke/Package.swift`
- Create: `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`

- [ ] **Step 1: Create the SwiftPM package manifest**

Create `Tools/MavioBackendSmoke/Package.swift`:

```swift
// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MavioBackendSmoke",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MavioBackendSmoke", targets: ["MavioBackendSmoke"])
    ],
    dependencies: [
        .package(path: "../../Packages/MavioNetwork")
    ],
    targets: [
        .executableTarget(
            name: "MavioBackendSmoke",
            dependencies: [
                .product(name: "MavioNetwork", package: "MavioNetwork")
            ]
        )
    ]
)
```

- [ ] **Step 2: Add CLI lifecycle implementation**

Create `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`:

```swift
import CryptoKit
import Darwin
import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

@main
struct MavioBackendSmoke {
    static func main() async {
        do {
            try await SmokeRunner().run()
            print("[smoke] complete")
        } catch {
            fputs("[smoke] failed \(describeBackendFailure(error))\n", stderr)
            exit(1)
        }
    }
}

private struct SmokeRunner {
    func run() async throws {
        let configuration = try SmokeConfiguration.load()
        let account = DisposableAccount.make()
        let authSession = MutableBearerAuthSession()
        let environment = try NetworkEnvironment(
            baseURL: configuration.baseURL,
            isDebug: configuration.baseURL.scheme?.lowercased() == "http"
        )
        let client = NetworkClient(
            environment: environment,
            authSession: authSession,
            deviceInfo: StaticDeviceInfoProvider(
                appCode: "mavio-ios-smoke",
                appVersion: "1.0",
                appPlatform: "CLI",
                appPlatformVersion: ProcessInfo.processInfo.operatingSystemVersionString
            ),
            logger: NoopNetworkLogger(),
            sessionConfiguration: .ephemeral
        )
        var cleanupToken: String?
        var lastStep = "start"

        func step(_ index: Int, _ label: String) {
            lastStep = "\(index)/14 \(label)"
            print("[\(index)/14] \(label) ...", terminator: " ")
        }

        func ok(_ detail: String = "ok") {
            print(detail)
        }

        do {
            step(1, "request register code")
            _ = try await client.send(MavioVerificationAPI.requestCode(email: account.email, purpose: .register))
            ok()

            step(2, "register disposable account")
            let registeredJwt = try await client.send(
                MavioAuthAPI.signIn(.emailRegister(
                    email: account.email,
                    passwordHash: account.initialPasswordHash,
                    code: configuration.verificationCode,
                    username: account.initialUsername
                ))
            )
            try assertFutureJwt(registeredJwt)
            cleanupToken = registeredJwt.token
            await authSession.update(token: registeredJwt.token)
            ok("ok email=\(account.email)")

            step(3, "fetch current user")
            let registeredUser = try await client.send(MavioUserAPI.me())
            guard registeredUser.email == account.email,
                  registeredUser.username == account.initialUsername,
                  registeredUser.hasPassword else {
                throw SmokeError.assertion("Registered user did not match disposable account.")
            }
            ok("ok user=\(registeredUser.id)")

            step(4, "refresh session")
            let refreshedJwt = try await client.send(MavioAuthAPI.refreshSession())
            try assertFutureJwt(refreshedJwt)
            cleanupToken = refreshedJwt.token
            await authSession.update(token: refreshedJwt.token)
            ok()

            step(5, "fetch user with refreshed token")
            let refreshedUser = try await client.send(MavioUserAPI.me())
            guard refreshedUser.id == registeredUser.id else {
                throw SmokeError.assertion("Refreshed token resolved to a different user.")
            }
            ok()

            step(6, "list sessions")
            let sessions = try await client.send(MavioAuthAPI.listSessions())
            guard sessions.contains(where: { $0.current }) else {
                throw SmokeError.assertion("No current session returned.")
            }
            ok("ok count=\(sessions.count)")

            step(7, "list credits")
            let credits = try await client.send(MavioUserAPI.listCredits())
            ok("ok count=\(credits.count)")

            step(8, "update username")
            let updatedUser = try await client.send(MavioUserAPI.updateProfile(username: account.updatedUsername))
            guard updatedUser.username == account.updatedUsername else {
                throw SmokeError.assertion("Username update did not persist.")
            }
            ok()

            step(9, "change password")
            _ = try await client.send(
                MavioUserAPI.changePassword(
                    oldPasswordHash: account.initialPasswordHash,
                    newPasswordHash: account.updatedPasswordHash
                )
            )
            ok()

            step(10, "old token unauthorized")
            do {
                _ = try await client.send(MavioUserAPI.me())
                throw SmokeError.assertion("Old token still authorized after password change.")
            } catch {
                try assertUnauthorized(error)
            }
            ok()

            step(11, "login with new password")
            let newPasswordJwt = try await client.send(
                MavioAuthAPI.signIn(.emailPassword(
                    email: account.email,
                    passwordHash: account.updatedPasswordHash
                ))
            )
            try assertFutureJwt(newPasswordJwt)
            cleanupToken = newPasswordJwt.token
            await authSession.update(token: newPasswordJwt.token)
            ok()

            step(12, "delete account")
            _ = try await client.send(MavioUserAPI.deleteAccount())
            cleanupToken = nil
            ok()

            step(13, "deleted token unauthorized")
            await authSession.update(token: newPasswordJwt.token)
            do {
                _ = try await client.send(MavioUserAPI.me())
                throw SmokeError.assertion("Deleted account token still authorized.")
            } catch {
                try assertUnauthorized(error)
            }
            ok()

            step(14, "lifecycle complete")
            ok()
        } catch {
            if let cleanupToken {
                await authSession.update(token: cleanupToken)
                do {
                    _ = try await client.send(MavioUserAPI.deleteAccount())
                    fputs("[smoke] cleanup deleted disposable account email=\(account.email)\n", stderr)
                } catch {
                    fputs("[smoke] cleanup failed email=\(account.email) lastStep=\(lastStep) error=\(describeBackendFailure(error))\n", stderr)
                }
            }
            throw SmokeError.context(lastStep: lastStep, email: account.email, underlying: error)
        }
    }
}

private struct SmokeConfiguration {
    let baseURL: URL
    let verificationCode: String

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> SmokeConfiguration {
        let baseURLString = environment["MAVIO_TEST_BASE_URL"] ?? "http://testing.api.mavio.ai:9000"
        guard let baseURL = URL(string: baseURLString) else {
            throw SmokeError.assertion("Invalid MAVIO_TEST_BASE_URL: \(baseURLString)")
        }

        return SmokeConfiguration(
            baseURL: baseURL,
            verificationCode: environment["MAVIO_TEST_VERIFICATION_CODE"] ?? "037941"
        )
    }
}

private struct DisposableAccount {
    let email: String
    let initialUsername: String
    let updatedUsername: String
    let initialPasswordHash: String
    let updatedPasswordHash: String

    static func make(now: Date = Date(), uuid: UUID = UUID()) -> DisposableAccount {
        let timestamp = Int(now.timeIntervalSince1970)
        let suffix = uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8)
        let token = "\(timestamp)\(suffix)"
        return DisposableAccount(
            email: "mavio-e2e-\(token)@example.com",
            initialUsername: "e2e_\(suffix)",
            updatedUsername: "e2e2_\(suffix)",
            initialPasswordHash: sha256Hex("mavio-initial-\(token)"),
            updatedPasswordHash: sha256Hex("mavio-updated-\(token)")
        )
    }

    private static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

private actor MutableBearerAuthSession:
    AuthSessionRefreshing,
    AuthSessionCurrentAccessTokenProviding {
    private var token: String?

    func update(token: String) {
        self.token = token
    }

    func clear() {
        token = nil
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await currentAccessTokenContext().token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let token, !token.isEmpty else {
            throw SmokeError.assertion("Bearer token is missing.")
        }
        return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
    }

    func handleRefreshFailure() async {
        clear()
    }
}

private enum SmokeError: Error, CustomStringConvertible {
    case assertion(String)
    case context(lastStep: String, email: String, underlying: Error)

    var description: String {
        switch self {
        case .assertion(let message):
            return message
        case .context(let lastStep, let email, let underlying):
            return "lastStep=\(lastStep) email=\(email) underlying=\(describeBackendFailure(underlying))"
        }
    }
}

private func assertFutureJwt(_ jwt: JwtDetail) throws {
    guard !jwt.token.isEmpty else {
        throw SmokeError.assertion("JWT token was empty.")
    }
    guard jwt.tokenType.lowercased() == "bearer" else {
        throw SmokeError.assertion("JWT token_type was \(jwt.tokenType), expected Bearer.")
    }
    guard jwt.expiresAtUnixSeconds > Int64(Date().timeIntervalSince1970) else {
        throw SmokeError.assertion("JWT expires_at was not in the future.")
    }
}

private func assertUnauthorized(_ error: Error) throws {
    switch error {
    case NetworkError.unauthorized:
        return
    case NetworkError.backend(let backend, let statusCode, _) where statusCode == 401 && backend.code == "Unauthorized":
        return
    default:
        throw SmokeError.assertion("Expected unauthorized error, got \(describeBackendFailure(error))")
    }
}

private func describeBackendFailure(_ error: Error) -> String {
    switch error {
    case let smoke as SmokeError:
        return smoke.description
    case NetworkError.backend(let backend, let statusCode, _):
        return "status=\(statusCode) code=\(backend.code) msg=\(backend.msg)"
    case NetworkError.unauthorized(let backend, _):
        return "status=401 code=\(backend?.code ?? "Unauthorized") msg=\(backend?.msg ?? "unauthorized")"
    default:
        return "\(error)"
    }
}
```

- [ ] **Step 3: Build the CLI**

Run:

```bash
swift build --package-path Tools/MavioBackendSmoke
```

Expected: build succeeds and creates `.build/debug/MavioBackendSmoke`.

- [ ] **Step 4: Run the CLI against the real backend**

Run:

```bash
MAVIO_TEST_VERIFICATION_CODE=037941 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
swift run --package-path Tools/MavioBackendSmoke MavioBackendSmoke
```

Expected: output reaches `[14/14] lifecycle complete ... ok` and exits 0. If it fails, inspect the printed backend `code/msg` and disposable account email before changing production code.

- [ ] **Step 5: Commit the CLI**

Run:

```bash
git add Tools/MavioBackendSmoke
git commit -m "test: add real backend smoke cli"
```

Expected: commit succeeds.

## Task 3: Real Backend XCTest Runner Script

**Files:**
- Create: `Scripts/run-real-backend-tests.sh`

- [ ] **Step 1: Add the runner script**

Create `Scripts/run-real-backend-tests.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT_DIR/Mavio.xcodeproj"
SCHEME="Mavio"
TEST_ID="MavioTests/RealBackendLifecycleTests"
SIM_NAME="${MAVIO_REAL_BACKEND_SIM_NAME:-Mavio Real Backend iPhone}"
BASE_URL="${MAVIO_TEST_BASE_URL:-http://testing.api.mavio.ai:9000}"
VERIFICATION_CODE="${MAVIO_TEST_VERIFICATION_CODE:-037941}"

run_with_timeout() {
  local timeout_seconds="$1"
  shift
  local tmp_stdout
  local tmp_stderr
  tmp_stdout="$(mktemp)"
  tmp_stderr="$(mktemp)"
  "$@" >"$tmp_stdout" 2>"$tmp_stderr" &
  local pid="$!"
  local elapsed=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$elapsed" -ge "$timeout_seconds" ]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      cat "$tmp_stdout"
      cat "$tmp_stderr" >&2
      rm -f "$tmp_stdout" "$tmp_stderr"
      echo "Command timed out after ${timeout_seconds}s: $*" >&2
      return 124
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done
  local status=0
  wait "$pid" || status="$?"
  cat "$tmp_stdout"
  cat "$tmp_stderr" >&2
  rm -f "$tmp_stdout" "$tmp_stderr"
  return "$status"
}

find_existing_destination_id() {
  run_with_timeout 30 xcodebuild -showdestinations -project "$PROJECT" -scheme "$SCHEME" |
    awk '
      /platform:iOS Simulator/ && /id:/ && /OS:/ {
        line=$0
        sub(/^.*id:/, "", line)
        sub(/,.*$/, "", line)
        print line
        exit
      }
    '
}

find_or_create_simulator_id() {
  local existing_id
  existing_id="$(find_existing_destination_id || true)"
  if [ -n "$existing_id" ]; then
    echo "$existing_id"
    return 0
  fi

  local devices_json
  devices_json="$(run_with_timeout 30 xcrun simctl list -j devices available)"
  local matching_id
  matching_id="$(printf '%s' "$devices_json" | SIM_NAME="$SIM_NAME" /usr/bin/ruby -rjson -e '
    data = JSON.parse(STDIN.read)
    data.fetch("devices").each_value do |devices|
      devices.each do |device|
        if device["name"] == ENV.fetch("SIM_NAME") && device["isAvailable"]
          puts device["udid"]
          exit 0
        end
      end
    end
  ')"
  if [ -n "$matching_id" ]; then
    echo "$matching_id"
    return 0
  fi

  local runtime_id
  runtime_id="$(run_with_timeout 30 xcrun simctl list -j runtimes | /usr/bin/ruby -rjson -e '
    data = JSON.parse(STDIN.read)
    runtime = data.fetch("runtimes")
      .select { |item| item["isAvailable"] && item["platform"] == "iOS" }
      .sort_by { |item| item["version"].to_s.split(".").map(&:to_i) }
      .last
    puts runtime.fetch("identifier") if runtime
  ')"
  if [ -z "$runtime_id" ]; then
    echo "No available iOS Simulator runtime found." >&2
    exit 2
  fi

  local device_type
  device_type="$(run_with_timeout 30 xcrun simctl list -j devicetypes | /usr/bin/ruby -rjson -e '
    data = JSON.parse(STDIN.read)
    preferred = data.fetch("devicetypes").find { |item| item["name"] == "iPhone 16" } ||
      data.fetch("devicetypes").find { |item| item["name"].start_with?("iPhone") }
    puts preferred.fetch("identifier") if preferred
  ')"
  if [ -z "$device_type" ]; then
    echo "No available iPhone Simulator device type found." >&2
    exit 2
  fi

  run_with_timeout 60 xcrun simctl create "$SIM_NAME" "$device_type" "$runtime_id"
}

simulator_id="$(find_or_create_simulator_id)"
echo "Using simulator: $simulator_id"
run_with_timeout 60 xcrun simctl boot "$simulator_id" || true
run_with_timeout 120 xcrun simctl bootstatus "$simulator_id" -b

cd "$ROOT_DIR"
MAVIO_REAL_BACKEND_TESTS=1 \
MAVIO_TEST_VERIFICATION_CODE="$VERIFICATION_CODE" \
MAVIO_TEST_BASE_URL="$BASE_URL" \
xcodebuild test \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "id=$simulator_id" \
  -only-testing:"$TEST_ID"
```

- [ ] **Step 2: Make the script executable**

Run:

```bash
chmod +x Scripts/run-real-backend-tests.sh
```

Expected: `test -x Scripts/run-real-backend-tests.sh` exits 0.

- [ ] **Step 3: Run shell syntax validation**

Run:

```bash
bash -n Scripts/run-real-backend-tests.sh
```

Expected: exits 0.

- [ ] **Step 4: Run the script**

Run:

```bash
Scripts/run-real-backend-tests.sh
```

Expected: it prints a concrete Simulator UUID, boots it, and runs only `MavioTests/RealBackendLifecycleTests`. If Simulator discovery times out, capture the timeout line and verify Task 2 CLI still passes.

- [ ] **Step 5: Commit the runner**

Run:

```bash
git add Scripts/run-real-backend-tests.sh
git commit -m "test: add real backend xctest runner"
```

Expected: commit succeeds.

## Task 4: Final Verification And Cleanup

**Files:**
- Read: `docs/superpowers/specs/2026-06-25-real-backend-lifecycle-testing-design.md`
- Read: `docs/superpowers/plans/2026-06-25-real-backend-lifecycle-testing.md`

- [ ] **Step 1: Run package regression tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all package tests pass.

- [ ] **Step 2: Run App test build**

Run:

```bash
xcodebuild build-for-testing \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 3: Run CLI real backend smoke**

Run:

```bash
MAVIO_TEST_VERIFICATION_CODE=037941 \
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
swift run --package-path Tools/MavioBackendSmoke MavioBackendSmoke
```

Expected: `[14/14] lifecycle complete ... ok`.

- [ ] **Step 4: Run opt-in XCTest through the runner**

Run:

```bash
Scripts/run-real-backend-tests.sh
```

Expected: `MavioTests/RealBackendLifecycleTests/testRealBackendEmailAccountLifecycle` passes. If Simulator execution cannot run on the machine, record the exact command output and include the successful CLI smoke result as the backend/SDK control.

- [ ] **Step 5: Confirm old contract did not return**

Run:

```bash
rg -n 'X-Client-Time|X-App-Id|X-OS-Name|X-OS-Version|X-Device-Model|/users/me/\\.refresh-token|TokenRefreshEndpoint' \
  Packages/MavioNetwork/Sources Mavio MavioTests Tools/MavioBackendSmoke -g '*.swift'
```

Expected: no production or new real-backend test code sends old headers or old refresh paths.

- [ ] **Step 6: Check git state**

Run:

```bash
git status --short
git -C Packages/MavioNetwork status --short
```

Expected: only the pre-existing untracked file may remain:

```text
?? docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md
```

- [ ] **Step 7: Final implementation commit if verification-only edits were needed**

If Task 4 required fixes, commit them:

```bash
git add MavioTests/RealBackendLifecycleTests.swift Tools/MavioBackendSmoke Scripts/run-real-backend-tests.sh
git commit -m "test: verify real backend lifecycle"
```

Expected: commit succeeds only when there are verification-driven edits.

## Self-Review

- Spec coverage: The plan covers opt-in App XCTest, Swift CLI smoke, Simulator destination runner, destructive account lifecycle, fixed verification code, generated disposable accounts, backend diagnostics, Bearer-only auth, and final verification.
- Cleanup coverage: The XCTest task uses explicit awaited cleanup on failure because Swift cannot await inside `defer`; this preserves the spec's safety intent without launching untracked cleanup work.
- Placeholder scan: No forbidden placeholder markers or unspecified implementation slots are intentionally left in this plan.
- Type consistency: The plan uses current source names: `MavioAuthAPI`, `MavioUserAPI`, `MavioVerificationAPI`, `JwtDetail`, `AuthPayload`, `CodePurpose`, `NetworkEnvironmentProviding`, `MavioAPIClient.Dependencies`, `AuthSessionCurrentAccessTokenProviding`, and `AuthSessionAccessContext`.
