import CryptoKit
import Foundation
@_spi(AuthSessionRefreshLoading) @testable import MavioNetwork
@testable import Mavio
import XCTest

final class RealBackendLifecycleTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()

        guard ProcessInfo.processInfo.environment["MAVIO_RUN_REAL_BACKEND_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run real backend lifecycle tests.")
        }
    }

    func testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle() async throws {
        let configuration = try RealBackendConfiguration.load()
        let context = try RealBackendLifecycleContext.make(configuration: configuration)
        defer { context.invalidateAndCancel() }
        let account = DisposableRealBackendAccount.make()
        var cleanupToken: String?

        do {
            try await context.client.send(
                MavioVerificationAPI.requestCode(email: account.email, purpose: .register)
            )

            let signIn = try await context.client.send(
                MavioAuthAPI.signIn(.emailRegister(
                    email: account.email,
                    passwordHash: account.passwordHash,
                    code: configuration.verificationCode,
                    username: account.username
                ))
            )
            XCTAssertValidBearerToken(signIn)

            cleanupToken = signIn.token
            await context.authSession.update(token: signIn.token)

            let profile = try await context.client.send(MavioUserAPI.me())
            XCTAssertEqual(profile.email?.lowercased(), account.email.lowercased())
            XCTAssertEqual(profile.username, account.username)

            _ = try await context.client.send(MavioUserAPI.listCredits())

            let refreshedSession = try await context.client.send(MavioAuthAPI.refreshSession())
            XCTAssertValidBearerToken(refreshedSession)

            cleanupToken = refreshedSession.token
            await context.authSession.update(token: refreshedSession.token)

            _ = try await context.client.send(MavioAuthAPI.listSessions())

            try await context.client.send(MavioUserAPI.deleteAccount())
            cleanupToken = nil
        } catch {
            if let cleanupToken {
                await context.authSession.update(token: cleanupToken)
                do {
                    try await context.client.send(MavioUserAPI.deleteAccount())
                } catch {
                    XCTFail("Failed to delete real backend test account \(account.email): \(error)")
                }
            }
            throw error
        }
    }
}

private struct RealBackendConfiguration: Sendable {
    let baseURL: URL
    let verificationCode: String

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> Self {
        let baseURLString = environment["MAVIO_REAL_BACKEND_BASE_URL"] ?? "http://testing.api.mavio.ai:9000"
        guard let baseURL = URL(string: baseURLString) else {
            XCTFail("Invalid MAVIO_REAL_BACKEND_BASE_URL: \(baseURLString)")
            throw NetworkError.invalidURL
        }

        return RealBackendConfiguration(baseURL: baseURL, verificationCode: "037941")
    }
}

private struct DisposableRealBackendAccount: Sendable {
    let email: String
    let passwordHash: String
    let username: String

    static func make(now: Date = Date(), uuid: UUID = UUID()) -> DisposableRealBackendAccount {
        let timestamp = Int(now.timeIntervalSince1970)
        let uuidPrefix = String(uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8))
        let timestampTail = String(String(timestamp).suffix(6))

        return DisposableRealBackendAccount(
            email: "mavio-ios-realbackend+\(timestamp)-\(uuidPrefix)@example.com",
            passwordHash: sha256Hex("mavio-ios-real-backend-tests-\(timestamp)-\(uuidPrefix)"),
            username: "rb\(timestampTail)\(uuidPrefix)"
        )
    }

    private static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

private struct RealBackendLifecycleContext: Sendable {
    let authSession: RealBackendAuthSession
    let client: MavioNetwork.NetworkClient

    static func make(configuration: RealBackendConfiguration) throws -> Self {
        let environment = try NetworkEnvironment(baseURL: configuration.baseURL, isDebug: true)
        let authSession = RealBackendAuthSession()
        let managedSession = MavioAPIClient.createCustomSession(
            configuration: SessionConfiguration(
                timeoutIntervalForRequest: 30.0,
                timeoutIntervalForResource: 60.0,
                requestCachePolicy: .reloadIgnoringLocalCacheData,
                urlCache: nil,
                networkServiceType: .default,
                cookiePolicy: .disabled
            )
        )
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: RealBackendEnvironmentProvider(environment: environment),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "mavio-ios-real-backend-tests",
                appVersion: "1.0",
                appPlatform: "iOS",
                appPlatformVersion: "RealBackendTests"
            ),
            authSession: authSession,
            logger: NoopNetworkLogger(),
            managedSession: managedSession
        )

        return RealBackendLifecycleContext(
            authSession: authSession,
            client: MavioAPIClient.makeClient(dependencies: dependencies)
        )
    }

    func invalidateAndCancel() {
        client.sessionOwner?.invalidateAndCancel()
    }
}

private struct RealBackendEnvironmentProvider: NetworkEnvironmentProviding {
    let environment: NetworkEnvironment
}

private actor RealBackendAuthSession: AuthSessionRefreshing, AuthSessionCurrentAccessTokenProviding {
    private var token: String?

    func update(token: String) {
        self.token = token
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await currentAccessTokenContext().token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let token, !token.isEmpty else {
            throw NetworkError.invalidRequest(reason: "Real backend test access token is missing.")
        }

        return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
    }

    func handleRefreshFailure() async {}
}

private func XCTAssertValidBearerToken(
    _ jwt: JwtDetail,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertFalse(jwt.token.isEmpty, file: file, line: line)
    XCTAssertEqual(jwt.tokenType.lowercased(), "bearer", file: file, line: line)
}
