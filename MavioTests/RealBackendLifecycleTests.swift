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
        var step = "created test context"

        do {
            step = "requesting verification code"
            _ = try await context.client.send(
                MavioVerificationAPI.requestCode(email: account.email, purpose: .register)
            )

            step = "registering email account"
            let signIn = try await context.client.send(
                MavioAuthAPI.signIn(.emailRegister(
                    email: account.email,
                    passwordHash: account.passwordHash,
                    code: configuration.verificationCode,
                    username: account.username
                ))
            )
            try validateBearerToken(signIn)

            cleanupToken = signIn.token
            await context.authSession.update(token: signIn.token)

            step = "loading registered profile"
            let profile = try await context.client.send(MavioUserAPI.me())
            try verifyDisposableAccountIdentity(profile, matches: account)

            step = "listing credits"
            _ = try await context.client.send(MavioUserAPI.listCredits())
            _ = try await context.client.send(MavioUserAPI.listCreditsToday())

            step = "refreshing session"
            let refreshedSession = try await context.client.send(MavioAuthAPI.refreshSession())
            try validateBearerToken(refreshedSession)

            cleanupToken = refreshedSession.token
            await context.authSession.update(token: refreshedSession.token)

            step = "running concurrent protected reads"
            try await assertConcurrentProtectedReadsSucceed(with: context.client, account: account)

            step = "listing sessions"
            let sessions = try await context.client.send(MavioAuthAPI.listSessions())
            guard sessions.contains(where: \.current) else {
                throw RealBackendLifecycleError.currentSessionMissing
            }

            step = "deleting verified disposable account"
            try await deleteVerifiedDisposableAccount(with: context.client, account: account)
            cleanupToken = nil
        } catch {
            XCTFail(diagnosticMessage(
                "Real backend lifecycle failed at step '\(step)': \(safeDiagnosticDescription(for: error))",
                configuration: configuration,
                account: account
            ))

            if let cleanupToken {
                await context.authSession.update(token: cleanupToken)
                do {
                    try await deleteVerifiedDisposableAccount(with: context.client, account: account)
                } catch {
                    XCTFail(diagnosticMessage(
                        "Failed to clean up verified disposable account: \(safeDiagnosticDescription(for: error))",
                        configuration: configuration,
                        account: account
                    ))
                }
            }
            throw error
        }
    }
}

final class RealBackendConfigurationTests: XCTestCase {
    func testLoadAcceptsRealBackendBaseURLAlias() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_REAL_BACKEND_BASE_URL": "https://real.example.test",
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://real.example.test")
    }

    func testLoadPrefersTestBaseURLOverRealBackendAlias() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_BASE_URL": "https://test.example.test",
            "MAVIO_REAL_BACKEND_BASE_URL": "https://real.example.test",
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://test.example.test")
    }

    func testLoadRequiresExplicitVerificationCodeByDefault() {
        XCTAssertThrowsError(try RealBackendConfiguration.load(environment: [:])) { error in
            guard case RealBackendLifecycleError.missingVerificationCode = error else {
                return XCTFail("Expected missingVerificationCode, got \(error)")
            }
        }
    }

    func testLoadRequiresExplicitBaseURLInReleaseGateMode() {
        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_RELEASE_GATE": "1",
                "MAVIO_TEST_VERIFICATION_CODE": "123456"
            ])
        ) { error in
            guard case RealBackendLifecycleError.missingReleaseGateBaseURL = error else {
                return XCTFail("Expected missingReleaseGateBaseURL, got \(error)")
            }
        }
    }

    func testLoadAllowsDefaultBaseURLOutsideReleaseGateMode() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://testing.api.mavio.ai:9000")
    }

    func testLoadRejectsCleartextBaseURLWithoutExplicitOptIn() {
        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_BASE_URL": "HTTP://testing.api.mavio.ai:9000",
                "MAVIO_TEST_VERIFICATION_CODE": "123456"
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1."
            )
        }
    }

    func testLoadAllowsCleartextBaseURLWithExplicitOptIn() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_BASE_URL": "http://localhost:9000",
            "MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND": "1",
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "http://localhost:9000")
    }

    func testLoadReleaseGateRejectsDefaultVerificationCodeFallback() {
        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_RELEASE_GATE": "1",
                "MAVIO_TEST_BASE_URL": "https://release-gate.example.test",
                "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
            ])
        ) { error in
            guard case RealBackendLifecycleError.missingReleaseGateVerificationCode = error else {
                return XCTFail("Expected missingReleaseGateVerificationCode, got \(error)")
            }
            XCTAssertEqual(String(describing: error), "MAVIO_RELEASE_GATE=1 requires an explicit verification code.")
        }
    }

    func testLoadAcceptsVerificationCodeFromTestEnvironmentFirst() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "123456",
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "654321"
        ])

        XCTAssertEqual(configuration.verificationCode, "123456")
    }

    func testLoadAcceptsVerificationCodeFromFileBeforeEnvironmentSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\n")

        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path,
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.verificationCode, "246810")
    }

    func testLoadRejectsMultilineVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\n135790\n")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
        }
    }

    func testLoadRejectsEmbeddedNewlineVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\n135790")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
            XCTAssertFalse(String(describing: error).contains("135790"))
        }
    }

    func testLoadRejectsLeadingNewlineVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "\n246810")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
        }
    }

    func testLoadRejectsCarriageReturnVerificationCodeFile() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\r\n")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
        }
    }

    func testLoadRejectsOversizedVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let secret = String(repeating: "1", count: 65)
        let fileURL = try makeVerificationCodeFile(contents: secret)

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=tooLarge pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains(secret))
        }
    }

    func testLoadRejectsDirectoryVerificationCodeFileWithoutLeakingPath() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-real-backend-code-dir-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directoryURL)
        }

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": directoryURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=notRegular pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(directoryURL.path))
        }
    }

    func testLoadAcceptsRealBackendVerificationCode() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "654321"
        ])

        XCTAssertEqual(configuration.verificationCode, "654321")
    }

    func testLoadOnlyUsesDefaultVerificationCodeWhenOptedIn() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
        ])

        XCTAssertEqual(configuration.verificationCode, "037941")
    }

    private func makeVerificationCodeFile(contents: String) throws -> URL {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-real-backend-code-\(UUID().uuidString)")
        try contents.write(to: fileURL, atomically: true, encoding: .utf8)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: fileURL)
        }
        return fileURL
    }
}

private struct RealBackendConfiguration: Sendable {
    private static let maxVerificationCodeFileBytes: UInt64 = 64

    let baseURL: URL
    let verificationCode: String

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> Self {
        let baseURLString = try baseURLString(environment: environment)
        guard let baseURL = URL(string: baseURLString) else {
            XCTFail("Invalid real backend base URL. baseURLPresent=true")
            throw NetworkError.invalidURL
        }
        try validateCleartextOptIn(baseURL: baseURL, environment: environment)

        return RealBackendConfiguration(
            baseURL: baseURL,
            verificationCode: try verificationCode(environment: environment)
        )
    }

    private static func baseURLString(environment: [String: String]) throws -> String {
        if let baseURL = nonEmpty(environment["MAVIO_TEST_BASE_URL"]) {
            return baseURL
        }
        if let baseURL = nonEmpty(environment["MAVIO_REAL_BACKEND_BASE_URL"]) {
            return baseURL
        }
        if environment["MAVIO_RELEASE_GATE"] == "1" {
            throw RealBackendLifecycleError.missingReleaseGateBaseURL
        }
        return "https://testing.api.mavio.ai:9000"
    }

    private static func validateCleartextOptIn(baseURL: URL, environment: [String: String]) throws {
        guard baseURL.scheme?.lowercased() == "http" else {
            return
        }
        guard environment["MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND"] == "1" else {
            throw RealBackendLifecycleError.cleartextBaseURLRequiresOptIn
        }
    }

    private static func verificationCode(environment: [String: String]) throws -> String {
        if let path = environment["MAVIO_TEST_VERIFICATION_CODE_FILE"], !path.isEmpty {
            return try readVerificationCodeFile(path)
        }

        if let path = environment["MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"], !path.isEmpty {
            return try readVerificationCodeFile(path)
        }

        if let code = environment["MAVIO_TEST_VERIFICATION_CODE"], !code.isEmpty {
            return code
        }

        if let code = environment["MAVIO_REAL_BACKEND_VERIFICATION_CODE"], !code.isEmpty {
            return code
        }

        if environment["MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE"] == "1" {
            if environment["MAVIO_RELEASE_GATE"] == "1" {
                throw RealBackendLifecycleError.missingReleaseGateVerificationCode
            }
            return "037941"
        }

        throw RealBackendLifecycleError.missingVerificationCode
    }

    private static func readVerificationCodeFile(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: path)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "notRegular")
        }
        let fileHandle = try FileHandle(forReadingFrom: url)
        defer {
            try? fileHandle.close()
        }
        let data = try fileHandle.read(upToCount: Int(maxVerificationCodeFileBytes) + 1) ?? Data()
        guard data.count <= Int(maxVerificationCodeFileBytes) else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "tooLarge")
        }
        guard let contents = String(data: data, encoding: .utf8) else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "invalidEncoding")
        }
        guard !contents.contains("\r") else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "multiLine")
        }
        let normalized = contents.hasSuffix("\n") ? String(contents.dropLast()) : contents
        guard normalized.rangeOfCharacter(from: .newlines) == nil else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "multiLine")
        }
        let value = normalized.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else {
            throw RealBackendLifecycleError.missingVerificationCode
        }
        return value
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return nil
        }
        return value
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

private enum RealBackendLifecycleError: Error, CustomStringConvertible {
    case missingVerificationCode
    case missingReleaseGateBaseURL
    case missingReleaseGateVerificationCode
    case cleartextBaseURLRequiresOptIn
    case invalidVerificationCodeFile(reason: String)
    case emptyToken
    case unexpectedTokenType(String)
    case expiredToken(expiresAtUnixSeconds: Int64)
    case profileEmailMismatch(expected: String, actual: String?)
    case profileUsernameMismatch(expected: String, actual: String)
    case profileInviteCodeMissing
    case currentSessionMissing

    var description: String {
        switch self {
        case .missingVerificationCode:
            return "Missing real backend verification code. Set MAVIO_TEST_VERIFICATION_CODE or MAVIO_REAL_BACKEND_VERIFICATION_CODE, or set MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1 for local manual fallback."
        case .missingReleaseGateBaseURL:
            return "MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL."
        case .missingReleaseGateVerificationCode:
            return "MAVIO_RELEASE_GATE=1 requires an explicit verification code."
        case .cleartextBaseURLRequiresOptIn:
            return "Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1."
        case .invalidVerificationCodeFile(let reason):
            return "Invalid verification code file. reason=\(reason) pathPresent=true"
        case .emptyToken:
            return "JWT token was empty."
        case .unexpectedTokenType(let tokenType):
            return "JWT token_type was '\(tokenType)', expected bearer."
        case .expiredToken(let expiresAtUnixSeconds):
            return "JWT expires_at \(expiresAtUnixSeconds) is not in the future."
        case .profileEmailMismatch(_, let actual):
            return "Profile email mismatch. expectedPresent=true actualPresent=\(actual != nil)"
        case .profileUsernameMismatch(let expected, let actual):
            return "Profile username mismatch. expected=\(expected) actual=\(actual)"
        case .profileInviteCodeMissing:
            return "Profile invite_code was empty."
        case .currentSessionMissing:
            return "Session list did not include a current session."
        }
    }
}

private func validateBearerToken(_ jwt: JwtDetail) throws {
    guard !jwt.token.isEmpty else {
        throw RealBackendLifecycleError.emptyToken
    }
    guard jwt.tokenType.lowercased() == "bearer" else {
        throw RealBackendLifecycleError.unexpectedTokenType(jwt.tokenType)
    }
    guard jwt.expiresAtUnixSeconds > Int64(Date().timeIntervalSince1970) else {
        throw RealBackendLifecycleError.expiredToken(expiresAtUnixSeconds: jwt.expiresAtUnixSeconds)
    }
}

private func verifyDisposableAccountIdentity(
    _ profile: UserView,
    matches account: DisposableRealBackendAccount
) throws {
    guard profile.email?.lowercased() == account.email.lowercased() else {
        throw RealBackendLifecycleError.profileEmailMismatch(
            expected: account.email,
            actual: profile.email
        )
    }
    guard profile.username == account.username else {
        throw RealBackendLifecycleError.profileUsernameMismatch(
            expected: account.username,
            actual: profile.username
        )
    }
    guard !profile.inviteCode.isEmpty else {
        throw RealBackendLifecycleError.profileInviteCodeMissing
    }
}

private func assertConcurrentProtectedReadsSucceed(
    with client: MavioNetwork.NetworkClient,
    account: DisposableRealBackendAccount
) async throws {
    async let profile = client.send(MavioUserAPI.me())
    async let sessions = client.send(MavioAuthAPI.listSessions())
    async let credits = client.send(MavioUserAPI.listCredits())
    async let todayCredits = client.send(MavioUserAPI.listCreditsToday())

    let loadedProfile = try await profile
    let loadedSessions = try await sessions
    _ = try await credits
    _ = try await todayCredits

    try verifyDisposableAccountIdentity(loadedProfile, matches: account)
    guard loadedSessions.contains(where: \.current) else {
        throw RealBackendLifecycleError.currentSessionMissing
    }
}

private func deleteVerifiedDisposableAccount(
    with client: MavioNetwork.NetworkClient,
    account: DisposableRealBackendAccount
) async throws {
    let profile = try await client.send(MavioUserAPI.me())
    try verifyDisposableAccountIdentity(profile, matches: account)
    _ = try await client.send(MavioUserAPI.deleteAccount())
}

private func diagnosticMessage(
    _ message: String,
    configuration: RealBackendConfiguration,
    account: DisposableRealBackendAccount
) -> String {
    [
        message,
        "baseURLPresent=true",
        "account=\(account.username)"
    ].joined(separator: " ")
}

private func safeDiagnosticDescription(for error: Error) -> String {
    if let networkError = error as? NetworkError {
        return networkError.diagnosticSummary
    }

    return String(describing: type(of: error))
}
