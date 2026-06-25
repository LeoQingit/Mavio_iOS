import CryptoKit
import Darwin
import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

@main
struct MavioBackendSmoke {
    static func main() async {
        do {
            let configuration = try SmokeConfiguration.load()
            let account = DisposableAccount.make()
            let runner = try SmokeRunner(configuration: configuration, account: account)
            try await runner.run()
            exit(0)
        } catch {
            fputs("[smoke] failed \(diagnosticDescription(for: error))\n", stderr)
            exit(1)
        }
    }
}

private final class SmokeRunner: @unchecked Sendable {
    private let configuration: SmokeConfiguration
    private let account: DisposableAccount
    private let authSession: MutableBearerAuthSession
    private let client: NetworkClient
    private var cleanupToken: String?
    private var verifiedDisposableAccount = false
    private var lastStep = "initializing"

    init(configuration: SmokeConfiguration, account: DisposableAccount) throws {
        self.configuration = configuration
        self.account = account
        self.authSession = MutableBearerAuthSession()
        self.client = NetworkClient(
            environment: try NetworkEnvironment(
                baseURL: configuration.baseURL,
                isDebug: configuration.baseURL.scheme?.lowercased() == "http"
            ),
            authSession: authSession,
            deviceInfo: StaticDeviceInfoProvider(
                appCode: "mavio-ios-smoke",
                appVersion: "1.0",
                appPlatform: "CLI",
                appPlatformVersion: ProcessInfo.processInfo.operatingSystemVersionString
            ),
            logger: NoopNetworkLogger(),
            sessionConfiguration: SessionConfiguration(
                timeoutIntervalForRequest: 30.0,
                timeoutIntervalForResource: 60.0,
                requestCachePolicy: .reloadIgnoringLocalCacheData,
                urlCache: nil,
                networkServiceType: .default,
                cookiePolicy: .disabled
            )
        )
    }

    func run() async throws {
        do {
            try await runLifecycle()
        } catch {
            await cleanupAfterFailure()
            throw SmokeFailure(lastStep: lastStep, account: account, underlying: error)
        }
    }

    private func runLifecycle() async throws {
        try await step(1, "request register code") {
            _ = try await client.send(
                MavioVerificationAPI.requestCode(email: account.email, purpose: .register)
            )
        }

        let signIn = try await step(2, "register disposable account") {
            try await client.send(
                MavioAuthAPI.signIn(.emailRegister(
                    email: account.email,
                    passwordHash: account.passwordHash,
                    code: configuration.verificationCode,
                    username: account.username
                ))
            )
        }
        try validateBearerToken(signIn)
        cleanupToken = signIn.token
        await authSession.update(token: signIn.token)

        let registeredProfile = try await step(3, "fetch current user") {
            try await client.send(MavioUserAPI.me())
        }
        try verifyDisposableAccountIdentity(registeredProfile, email: account.email, username: account.username)
        guard registeredProfile.hasPassword else {
            throw SmokeError.profileHasNoPassword
        }
        verifiedDisposableAccount = true
        let userID = registeredProfile.id

        let refreshed = try await step(4, "refresh session") {
            try await client.send(MavioAuthAPI.refreshSession())
        }
        try validateBearerToken(refreshed)
        cleanupToken = refreshed.token
        await authSession.update(token: refreshed.token)

        let refreshedProfile = try await step(5, "fetch user with refreshed token") {
            try await client.send(MavioUserAPI.me())
        }
        guard refreshedProfile.id == userID else {
            throw SmokeError.userIDMismatch(expected: userID, actual: refreshedProfile.id)
        }

        try await step(6, "list sessions") {
            let sessions = try await client.send(MavioAuthAPI.listSessions())
            guard sessions.contains(where: \.current) else {
                throw SmokeError.currentSessionMissing
            }
        }

        try await step(7, "list credits") {
            _ = try await client.send(MavioUserAPI.listCredits())
        }

        let updatedProfile = try await step(8, "update username") {
            try await client.send(MavioUserAPI.updateProfile(username: account.updatedUsername))
        }
        try verifyDisposableAccountIdentity(updatedProfile, email: account.email, username: account.updatedUsername)

        let tokenBeforePasswordChange = cleanupToken
        try await step(9, "change password") {
            _ = try await client.send(MavioUserAPI.changePassword(
                oldPasswordHash: account.passwordHash,
                newPasswordHash: account.updatedPasswordHash
            ))
        }

        try await step(10, "verify old token unauthorized") {
            guard let tokenBeforePasswordChange else {
                throw SmokeError.missingCleanupToken
            }
            await authSession.update(token: tokenBeforePasswordChange)
            do {
                _ = try await client.send(MavioUserAPI.me())
                throw SmokeError.oldTokenStillAuthorizedAfterPasswordChange
            } catch let error as SmokeError {
                throw error
            } catch {
                guard isUnauthorized(error) else {
                    throw error
                }
            }
        }

        let passwordSignIn = try await step(11, "login with new password") {
            try await client.send(
                MavioAuthAPI.signIn(.emailPassword(
                    email: account.email,
                    passwordHash: account.updatedPasswordHash
                ))
            )
        }
        try validateBearerToken(passwordSignIn)
        cleanupToken = passwordSignIn.token
        await authSession.update(token: passwordSignIn.token)

        let deletedToken = passwordSignIn.token
        try await step(12, "delete account") {
            try await deleteVerifiedDisposableAccount(expectedUsername: account.updatedUsername)
            cleanupToken = nil
            verifiedDisposableAccount = false
        }

        try await step(13, "deleted token unauthorized") {
            await authSession.update(token: deletedToken)
            do {
                _ = try await client.send(MavioUserAPI.me())
                throw SmokeError.deletedTokenStillAuthorized
            } catch let error as SmokeError {
                throw error
            } catch {
                guard isUnauthorized(error) else {
                    throw error
                }
            }
        }

        try await step(14, "lifecycle complete") {}
    }

    private func cleanupAfterFailure() async {
        guard verifiedDisposableAccount else {
            return
        }

        if let cleanupToken {
            do {
                await authSession.update(token: cleanupToken)
                try await deleteVerifiedDisposableAccount(acceptedUsernames: cleanupUsernames)
                fputs("[smoke] cleanup deleted verified disposable account email=\(account.email)\n", stderr)
                return
            } catch {
                fputs(
                    "[smoke] cleanup current token failed email=\(account.email) diagnostic=\(diagnosticDescription(for: error))\n",
                    stderr
                )
            }
        }

        do {
            let fallbackSignIn = try await client.send(
                MavioAuthAPI.signIn(.emailPassword(
                    email: account.email,
                    passwordHash: account.updatedPasswordHash
                ))
            )
            try validateBearerToken(fallbackSignIn)
            await authSession.update(token: fallbackSignIn.token)
            try await deleteVerifiedDisposableAccount(acceptedUsernames: cleanupUsernames)
            fputs(
                "[smoke] cleanup fallback deleted verified disposable account email=\(account.email)\n",
                stderr
            )
        } catch {
            fputs(
                "[smoke] cleanup fallback failed email=\(account.email) diagnostic=\(diagnosticDescription(for: error))\n",
                stderr
            )
        }
    }

    private var cleanupUsernames: [String] {
        [account.updatedUsername, account.username]
    }

    private func deleteVerifiedDisposableAccount(expectedUsername: String) async throws {
        let profile = try await client.send(MavioUserAPI.me())
        try verifyDisposableAccountIdentity(profile, email: account.email, username: expectedUsername)
        _ = try await client.send(MavioUserAPI.deleteAccount())
    }

    private func deleteVerifiedDisposableAccount(acceptedUsernames: [String]) async throws {
        let profile = try await client.send(MavioUserAPI.me())
        try verifyDisposableAccountIdentity(profile, email: account.email, acceptedUsernames: acceptedUsernames)
        _ = try await client.send(MavioUserAPI.deleteAccount())
    }

    @discardableResult
    private func step<Value>(
        _ index: Int,
        _ label: String,
        operation: () async throws -> Value
    ) async throws -> Value {
        lastStep = label
        print("[\(index)/14] \(label) ...", terminator: "")
        fflush(stdout)
        do {
            let value = try await operation()
            print(" ok")
            return value
        } catch {
            print(" failed")
            throw error
        }
    }
}

private struct SmokeConfiguration: Sendable {
    let baseURL: URL
    let verificationCode: String

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> Self {
        let baseURLString = environment["MAVIO_TEST_BASE_URL"] ?? "http://testing.api.mavio.ai:9000"
        guard let baseURL = URL(string: baseURLString) else {
            throw SmokeError.invalidBaseURL(baseURLString)
        }

        return SmokeConfiguration(
            baseURL: baseURL,
            verificationCode: environment["MAVIO_TEST_VERIFICATION_CODE"] ?? "037941"
        )
    }
}

private struct DisposableAccount: Sendable {
    let email: String
    let passwordHash: String
    let updatedPasswordHash: String
    let username: String
    let updatedUsername: String

    static func make(now: Date = Date(), uuid: UUID = UUID()) -> Self {
        let timestamp = Int(now.timeIntervalSince1970)
        let compactUUID = uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let uuidPrefix = String(compactUUID.prefix(8))
        let suffix = "\(String(String(timestamp).suffix(4)))\(uuidPrefix)"

        return DisposableAccount(
            email: "mavio-e2e-\(timestamp)\(uuidPrefix)@example.com",
            passwordHash: sha256Hex("mavio-ios-smoke-password-\(timestamp)-\(uuidPrefix)"),
            updatedPasswordHash: sha256Hex("mavio-ios-smoke-updated-password-\(timestamp)-\(uuidPrefix)"),
            username: "e2e\(suffix)",
            updatedUsername: "e2e2\(suffix)"
        )
    }

    private static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

private actor MutableBearerAuthSession: AuthSessionRefreshing, AuthSessionCurrentAccessTokenProviding {
    private var token: String?

    func update(token: String?) {
        self.token = token
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await currentAccessTokenContext().token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let token, !token.isEmpty else {
            throw NetworkError.invalidRequest(reason: "Smoke access token is missing.")
        }

        return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
    }

    func handleRefreshFailure() async {}
}

private struct SmokeFailure: Error, CustomStringConvertible {
    let lastStep: String
    let account: DisposableAccount
    let underlying: Error

    var description: String {
        [
            "lastStep=\"\(lastStep)\"",
            "email=\(account.email)",
            "username=\(account.username)",
            "error=\(diagnosticDescription(for: underlying))"
        ].joined(separator: " ")
    }
}

private enum SmokeError: Error, CustomStringConvertible {
    case invalidBaseURL(String)
    case emptyToken
    case unexpectedTokenType(String)
    case expiredToken(expiresAtUnixSeconds: Int64)
    case profileEmailMismatch(expected: String, actual: String?)
    case profileUsernameMismatch(expected: String, actual: String)
    case profileHasNoPassword
    case userIDMismatch(expected: String, actual: String)
    case currentSessionMissing
    case missingCleanupToken
    case oldTokenStillAuthorizedAfterPasswordChange
    case deletedTokenStillAuthorized

    var description: String {
        switch self {
        case .invalidBaseURL(let value):
            return "Invalid MAVIO_TEST_BASE_URL: \(value)"
        case .emptyToken:
            return "JWT token was empty."
        case .unexpectedTokenType(let tokenType):
            return "JWT token_type was '\(tokenType)', expected bearer."
        case .expiredToken(let expiresAtUnixSeconds):
            return "JWT expires_at \(expiresAtUnixSeconds) is not in the future."
        case .profileEmailMismatch(let expected, let actual):
            return "Profile email mismatch. expected=\(expected) actual=\(actual ?? "nil")"
        case .profileUsernameMismatch(let expected, let actual):
            return "Profile username mismatch. expected=\(expected) actual=\(actual)"
        case .profileHasNoPassword:
            return "Profile has_password was false."
        case .userIDMismatch(let expected, let actual):
            return "User id mismatch. expected=\(expected) actual=\(actual)"
        case .currentSessionMissing:
            return "Session list did not include a current session."
        case .missingCleanupToken:
            return "Expected cleanup token was missing."
        case .oldTokenStillAuthorizedAfterPasswordChange:
            return "Old token remained authorized after password change."
        case .deletedTokenStillAuthorized:
            return "Deleted account token remained authorized."
        }
    }
}

private func validateBearerToken(_ jwt: JwtDetail) throws {
    guard !jwt.token.isEmpty else {
        throw SmokeError.emptyToken
    }
    guard jwt.tokenType.lowercased() == "bearer" else {
        throw SmokeError.unexpectedTokenType(jwt.tokenType)
    }
    guard jwt.expiresAtUnixSeconds > Int64(Date().timeIntervalSince1970) else {
        throw SmokeError.expiredToken(expiresAtUnixSeconds: jwt.expiresAtUnixSeconds)
    }
}

private func verifyDisposableAccountIdentity(_ profile: UserView, email: String, username: String) throws {
    guard profile.email?.lowercased() == email.lowercased() else {
        throw SmokeError.profileEmailMismatch(expected: email, actual: profile.email)
    }
    guard profile.username == username else {
        throw SmokeError.profileUsernameMismatch(expected: username, actual: profile.username)
    }
}

private func verifyDisposableAccountIdentity(
    _ profile: UserView,
    email: String,
    acceptedUsernames: [String]
) throws {
    guard profile.email?.lowercased() == email.lowercased() else {
        throw SmokeError.profileEmailMismatch(expected: email, actual: profile.email)
    }
    guard acceptedUsernames.contains(profile.username) else {
        throw SmokeError.profileUsernameMismatch(
            expected: acceptedUsernames.joined(separator: "|"),
            actual: profile.username
        )
    }
}

private func isUnauthorized(_ error: Error) -> Bool {
    guard let networkError = error as? NetworkError else {
        return false
    }

    if case .unauthorized = networkError {
        return true
    }

    return false
}

private func diagnosticDescription(for error: Error) -> String {
    if let smokeFailure = error as? SmokeFailure {
        return smokeFailure.description
    }
    if let smokeError = error as? SmokeError {
        return smokeError.description
    }
    if let networkError = error as? NetworkError {
        switch networkError {
        case .unauthorized(let backend, _):
            if let backend {
                return [
                    networkError.diagnosticSummary,
                    "backendCode=\(backend.code)",
                    "backendMsg=\"\(backend.msg)\"",
                    "backendStatus=401"
                ].joined(separator: " ")
            }
        case .backend(let backend, let statusCode, _):
            return [
                networkError.diagnosticSummary,
                "backendCode=\(backend.code)",
                "backendMsg=\"\(backend.msg)\"",
                "backendStatus=\(statusCode)"
            ].joined(separator: " ")
        case .httpStatus(let statusCode, _):
            return [
                networkError.diagnosticSummary,
                "backendStatus=\(statusCode)"
            ].joined(separator: " ")
        default:
            break
        }
        return networkError.diagnosticSummary
    }

    return String(describing: error)
}
