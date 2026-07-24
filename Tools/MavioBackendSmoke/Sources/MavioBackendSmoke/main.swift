import CryptoKit
import Darwin
import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

struct MavioBackendSmoke {
    static func run() async {
        do {
            let configuration = try SmokeConfiguration.load()
            let account = DisposableAccount.make()
            let runner = try SmokeRunner(configuration: configuration, account: account)
            try await runner.run()
            if configuration.runExtended {
                try await ExtendedSmokeRunner(configuration: configuration).run()
            } else {
                print("[extended] SKIP (set MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1 to enable)")
            }
            exit(0)
        } catch {
            fputs("[smoke] failed \(diagnosticDescription(for: error))\n", stderr)
            exit(1)
        }
    }
}

await MavioBackendSmoke.run()

private final class SmokeRunner: @unchecked Sendable {
    private let configuration: SmokeConfiguration
    private let account: DisposableAccount
    private let authSession: MutableBearerAuthSession
    private let client: NetworkClient
    private var cleanupToken: String?
    private var verifiedDisposableAccount = false
    private var lastStep = "initializing"
    private var cleanupDiagnostics: [String] = []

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
                cookiePolicy: .disabled,
                bypassSystemProxy: true
            )
        )
    }

    func run() async throws {
        do {
            try await runLifecycle()
        } catch {
            await cleanupAfterFailure()
            throw SmokeFailure(
                lastStep: lastStep,
                account: account,
                underlying: error,
                cleanupDiagnostics: cleanupDiagnostics
            )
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
        let cleaner = SmokeFailureCleaner(
            cleanupToken: cleanupToken,
            verifiedDisposableAccount: verifiedDisposableAccount,
            updatedPasswordHash: account.updatedPasswordHash,
            originalPasswordHash: account.passwordHash,
            cleanupWithCurrentToken: { [self, authSession, cleanupUsernames, account] token in
                await authSession.update(token: token)
                try await self.deleteVerifiedDisposableAccount(acceptedUsernames: cleanupUsernames)
                fputs("[smoke] cleanup deleted verified disposable account account=\(account.logIdentifier)\n", stderr)
            },
            cleanupWithPasswordHash: { [self, authSession, account, cleanupUsernames, client] passwordHash in
                let fallbackSignIn = try await client.send(
                    MavioAuthAPI.signIn(.emailPassword(
                        email: account.email,
                        passwordHash: passwordHash
                    ))
                )
                try validateBearerToken(fallbackSignIn)
                await authSession.update(token: fallbackSignIn.token)
                try await self.deleteVerifiedDisposableAccount(acceptedUsernames: cleanupUsernames)
                fputs(
                    "[smoke] cleanup fallback deleted verified disposable account account=\(account.logIdentifier)\n",
                    stderr
                )
            },
            recordDiagnostic: { [weak self, account] attempt, diagnostic in
                switch attempt {
                case .currentToken:
                    self?.cleanupDiagnostics.append("current token: \(diagnostic)")
                    fputs(
                        "[smoke] cleanup current token failed account=\(account.logIdentifier) diagnostic=\(diagnostic)\n",
                        stderr
                    )
                case .fallbackPassword:
                    self?.cleanupDiagnostics.append("fallback password: \(diagnostic)")
                    fputs(
                        "[smoke] cleanup fallback attempt failed account=\(account.logIdentifier) diagnostic=\(diagnostic)\n",
                        stderr
                    )
                }
            }
        )
        await cleaner.cleanupAfterFailure()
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

enum SmokeCleanupAttempt: Sendable {
    case currentToken
    case fallbackPassword
}

struct SmokeFailureCleaner {
    let cleanupToken: String?
    let verifiedDisposableAccount: Bool
    let updatedPasswordHash: String
    let originalPasswordHash: String
    let cleanupWithCurrentToken: (String) async throws -> Void
    let cleanupWithPasswordHash: (String) async throws -> Void
    let recordDiagnostic: (SmokeCleanupAttempt, String) -> Void

    func cleanupAfterFailure() async {
        guard cleanupToken != nil || verifiedDisposableAccount else {
            return
        }

        if let cleanupToken {
            do {
                try await cleanupWithCurrentToken(cleanupToken)
                return
            } catch {
                recordDiagnostic(.currentToken, diagnosticDescription(for: error))
            }
        }

        for passwordHash in [updatedPasswordHash, originalPasswordHash] {
            do {
                try await cleanupWithPasswordHash(passwordHash)
                return
            } catch {
                recordDiagnostic(.fallbackPassword, diagnosticDescription(for: error))
            }
        }
    }
}

struct SmokeConfiguration: Sendable {
    private static let maxVerificationCodeFileBytes: UInt64 = 64

    let baseURL: URL
    let verificationCode: String
    let runExtended: Bool

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> Self {
        let baseURLString = try baseURLString(environment: environment)
        guard let baseURL = URL(string: baseURLString) else {
            throw SmokeError.invalidBaseURL(baseURLString)
        }
        if baseURL.scheme?.lowercased() == "http",
           environment["MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND"] != "1" {
            throw SmokeError.cleartextBaseURLNotAllowed
        }

        return SmokeConfiguration(
            baseURL: baseURL,
            verificationCode: try verificationCode(environment: environment),
            runExtended: environment["MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS"] == "1"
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
            throw SmokeError.missingReleaseGateBaseURL
        }
        return "https://testing.api.volosophy.ai"
    }

    private static func verificationCode(environment: [String: String]) throws -> String {
        if let code = try verificationCodeFile(environment["MAVIO_TEST_VERIFICATION_CODE_FILE"]) {
            return code
        }
        if let code = try verificationCodeFile(environment["MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"]) {
            return code
        }
        if let code = environment["MAVIO_TEST_VERIFICATION_CODE"], !code.isEmpty {
            return code
        }
        if let code = environment["MAVIO_REAL_BACKEND_VERIFICATION_CODE"], !code.isEmpty {
            return code
        }
        if environment["MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE"] == "1" {
            if environment["MAVIO_RELEASE_GATE"] == "1" {
                throw SmokeError.missingReleaseGateVerificationCode
            }
            return "037941"
        }
        throw SmokeError.missingVerificationCode
    }

    private static func verificationCodeFile(_ path: String?) throws -> String? {
        guard let path, !path.isEmpty else {
            return nil
        }

        let url = URL(fileURLWithPath: path)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular else {
            throw SmokeError.invalidVerificationCodeFile(reason: "notRegular")
        }
        let fileHandle = try FileHandle(forReadingFrom: url)
        defer {
            try? fileHandle.close()
        }
        let data = try fileHandle.read(upToCount: Int(maxVerificationCodeFileBytes) + 1) ?? Data()
        guard data.count <= Int(maxVerificationCodeFileBytes) else {
            throw SmokeError.invalidVerificationCodeFile(reason: "tooLarge")
        }
        guard let contents = String(data: data, encoding: .utf8) else {
            throw SmokeError.invalidVerificationCodeFile(reason: "invalidEncoding")
        }
        guard !contents.contains("\r") else {
            throw SmokeError.invalidVerificationCodeFile(reason: "multiLine")
        }
        let normalized = contents.hasSuffix("\n") ? String(contents.dropLast()) : contents
        guard normalized.rangeOfCharacter(from: .newlines) == nil else {
            throw SmokeError.invalidVerificationCodeFile(reason: "multiLine")
        }
        let code = normalized.trimmingCharacters(in: .whitespaces)
        guard !code.isEmpty else {
            throw SmokeError.missingVerificationCode
        }
        return code
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return nil
        }
        return value
    }
}

struct DisposableAccount: Sendable {
    let email: String
    let passwordHash: String
    let updatedPasswordHash: String
    let username: String
    let updatedUsername: String

    var logIdentifier: String {
        username
    }

    static func make(now: Date = Date(), uuid: UUID = UUID()) -> Self {
        let timestamp = Int(now.timeIntervalSince1970)
        let compactUUID = uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let uuidPrefix = String(compactUUID.prefix(8))

        return DisposableAccount(
            email: "mavio-e2e-\(timestamp)\(uuidPrefix)@example.com",
            passwordHash: sha256Hex("mavio-ios-smoke-password-\(timestamp)-\(uuidPrefix)"),
            updatedPasswordHash: sha256Hex("mavio-ios-smoke-updated-password-\(timestamp)-\(uuidPrefix)"),
            username: "mav\(timestamp)\(String(uuidPrefix.prefix(3)))",
            updatedUsername: "mvu\(timestamp)\(String(uuidPrefix.prefix(3)))"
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

struct SmokeFailure: Error, CustomStringConvertible {
    let lastStep: String
    let account: DisposableAccount
    let underlying: Error
    let cleanupDiagnostics: [String]

    var description: String {
        var fields = [
            "lastStep=\"\(lastStep)\"",
            "account=\(account.logIdentifier)",
            "error=\(diagnosticDescription(for: underlying))"
        ]
        if !cleanupDiagnostics.isEmpty {
            fields.append("cleanupDiagnostics=\"\(cleanupDiagnostics.joined(separator: " | "))\"")
        }
        return fields.joined(separator: " ")
    }
}

enum SmokeError: Error, CustomStringConvertible {
    case invalidBaseURL(String)
    case cleartextBaseURLNotAllowed
    case missingReleaseGateBaseURL
    case missingReleaseGateVerificationCode
    case invalidVerificationCodeFile(reason: String)
    case missingVerificationCode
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
        case .invalidBaseURL:
            return "Invalid MAVIO_TEST_BASE_URL. baseURLPresent=true"
        case .cleartextBaseURLNotAllowed:
            return "Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1. baseURLPresent=true"
        case .missingReleaseGateBaseURL:
            return "MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL."
        case .missingReleaseGateVerificationCode:
            return "MAVIO_RELEASE_GATE=1 requires an explicit verification code."
        case .invalidVerificationCodeFile(let reason):
            return "Invalid verification code file. reason=\(reason) pathPresent=true"
        case .missingVerificationCode:
            return "Missing real backend verification code. Set MAVIO_TEST_VERIFICATION_CODE or MAVIO_REAL_BACKEND_VERIFICATION_CODE, or set MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1 for local manual fallback."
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
            if backend != nil {
                return [
                    networkError.diagnosticSummary,
                    "backendCodePresent=\(backend?.code.isEmpty == false)",
                    "backendStatus=401"
                ].joined(separator: " ")
            }
        case .backend(_, let statusCode, _):
            return [
                networkError.diagnosticSummary,
                "backendCodePresent=\(backendCodePresent(networkError))",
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

private func backendCodePresent(_ error: NetworkError) -> Bool {
    if case .backend(let backend, _, _) = error {
        return !backend.code.isEmpty
    }
    return false
}
