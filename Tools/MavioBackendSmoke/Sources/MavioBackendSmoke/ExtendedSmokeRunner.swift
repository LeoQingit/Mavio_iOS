import CryptoKit
import Foundation
@_spi(AuthSessionRefreshLoading) import MavioNetwork

final class ExtendedSmokeRunner: @unchecked Sendable {
    private let configuration: SmokeConfiguration
    private let authSession = ExtendedBearerAuthSession()
    private let client: NetworkClient
    private let primary = ExtendedAccountLease(account: .make())
    private let invitee = ExtendedAccountLease(account: .make())
    private var lastCase = "EXTENDED preflight"
    private var completedCases: [String] = []

    init(configuration: SmokeConfiguration) throws {
        self.configuration = configuration
        client = NetworkClient(
            environment: try NetworkEnvironment(
                baseURL: configuration.baseURL,
                isDebug: configuration.baseURL.scheme?.lowercased() == "http"
            ),
            authSession: authSession,
            deviceInfo: StaticDeviceInfoProvider(
                appCode: "mavio-ios-extended-smoke",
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
        print("[extended] running deterministic endpoint and error matrix")
        do {
            try await runMatrix()
            print("[extended] PASS cases=\(completedCases.count)")
        } catch {
            let cleanupDiagnostics = await cleanupAll()
            throw ExtendedSmokeFailure(
                lastCase: lastCase,
                underlying: error,
                cleanupDiagnostics: cleanupDiagnostics
            )
        }
    }

    private func runMatrix() async throws {
        try await expectedFailure("VC-4", "reject malformed verification email") {
            _ = try await client.send(
                MavioVerificationAPI.requestCode(email: "not-an-email", purpose: .register)
            )
        }

        try await success("VC-1", "request primary registration code") {
            _ = try await client.send(
                MavioVerificationAPI.requestCode(email: primary.currentEmail, purpose: .register)
            )
        }
        try await expectedFailure("VC-5", "surface verification resend throttle") {
            _ = try await client.send(
                MavioVerificationAPI.requestCode(email: primary.currentEmail, purpose: .register)
            )
        }
        try await expectedFailure("RG-3", "reject wrong registration code") {
            _ = try await client.send(MavioAuthAPI.signIn(.emailRegister(
                email: primary.currentEmail,
                passwordHash: primary.currentPasswordHash,
                code: wrongVerificationCode
            )))
        }

        let primaryJWT = try await success("RG-1/RG-8", "register primary account") {
            try await client.send(MavioAuthAPI.signIn(.emailRegister(
                email: primary.currentEmail,
                passwordHash: primary.currentPasswordHash,
                code: configuration.verificationCode
            )))
        }
        try validateExtendedBearerToken(primaryJWT)
        primary.recordToken(primaryJWT.token)
        await authSession.update(token: primaryJWT.token)
        try await primary.captureIdentity(using: client)

        try await expectedFailure("RG-2", "reject duplicate registration") {
            _ = try await client.send(MavioAuthAPI.signIn(.emailRegister(
                email: primary.currentEmail,
                passwordHash: primary.currentPasswordHash,
                code: configuration.verificationCode
            )))
        }
        try await expectedFailure("RG-5", "reject wrong password") {
            _ = try await client.send(MavioAuthAPI.signIn(.emailPassword(
                email: primary.currentEmail,
                passwordHash: sha256Hex("wrong-password")
            )))
        }
        try await expectedFailure("RG-6", "reject unknown email") {
            _ = try await client.send(MavioAuthAPI.signIn(.emailPassword(
                email: "missing-\(UUID().uuidString.lowercased())@example.com",
                passwordHash: primary.currentPasswordHash
            )))
        }

        try await success("VC-2", "request change-email code") {
            _ = try await client.send(MavioVerificationAPI.requestCode(
                email: primary.changedEmail,
                purpose: .changeEmail
            ))
        }
        try await success("VC-3", "request reset-password code") {
            _ = try await client.send(MavioVerificationAPI.requestCode(
                email: primary.currentEmail,
                purpose: .resetPassword
            ))
        }

        let secondJWT = try await passwordLogin(primary)
        primary.recordToken(secondJWT.token)
        await authSession.update(token: primaryJWT.token)
        let sessionsBeforeRevoke = try await success("SS-2", "create and list second session") {
            try await client.send(MavioAuthAPI.listSessions())
        }
        guard sessionsBeforeRevoke.count >= 2,
              sessionsBeforeRevoke.filter(\.current).count == 1,
              let otherSession = sessionsBeforeRevoke.first(where: { !$0.current }) else {
            throw ExtendedSmokeError.sessionTopologyMismatch
        }
        try await success("SS-3", "revoke other session") {
            _ = try await client.send(try MavioAuthAPI.revokeSession(id: otherSession.id))
        }
        let sessionsAfterRevoke = try await client.send(MavioAuthAPI.listSessions())
        guard !sessionsAfterRevoke.contains(where: { $0.id == otherSession.id }) else {
            throw ExtendedSmokeError.revokedSessionStillListed
        }
        await authSession.update(token: secondJWT.token)
        try await expectUnauthorized("SS-3", "reject revoked session token") {
            _ = try await client.send(MavioUserAPI.me())
        }

        let selfRevokeJWT = try await passwordLogin(primary)
        primary.recordToken(selfRevokeJWT.token)
        await authSession.update(token: selfRevokeJWT.token)
        let currentSession = try await client.send(MavioAuthAPI.listSessions()).first(where: \.current)
        guard let currentSession else { throw ExtendedSmokeError.currentSessionMissing }
        try await success("SS-4", "revoke current session by id") {
            _ = try await client.send(try MavioAuthAPI.revokeSession(id: currentSession.id))
        }
        try await expectUnauthorized("SS-4", "reject self-revoked token") {
            _ = try await client.send(MavioUserAPI.me())
        }

        let signOutJWT = try await passwordLogin(primary)
        primary.recordToken(signOutJWT.token)
        await authSession.update(token: signOutJWT.token)
        try await success("SS-5", "sign out current session") {
            _ = try await client.send(MavioAuthAPI.signOut())
        }
        try await expectUnauthorized("SS-5", "reject signed-out token") {
            _ = try await client.send(MavioUserAPI.me())
        }
        await authSession.update(token: primaryJWT.token)

        let fullProfile = try await success("PR-3", "update full profile") {
            try await client.send(MavioUserAPI.updateProfile(UpdateProfilePayload(
                birthday: "1990-06-15",
                gender: .undisclosed,
                dominantHand: .right,
                height: HeightInput(value: 180, unit: .centimeters),
                weight: WeightInput(value: 72.5, unit: .kilograms),
                ntrp: 4.0
            )))
        }
        guard fullProfile.birthday == "1990-06-15",
              fullProfile.gender == GenderInput.undisclosed.rawValue,
              fullProfile.dominantHand == DominantHandInput.right.rawValue,
              fullProfile.height == HeightView(value: 180, unit: HeightUnitInput.centimeters.rawValue),
              fullProfile.weight == WeightView(value: 72.5, unit: WeightUnitInput.kilograms.rawValue),
              fullProfile.ntrp == 4.0 else {
            throw ExtendedSmokeError.profileRoundTripMismatch
        }
        try await expectedFailure("PR-4", "reject invalid username") {
            _ = try await client.send(MavioUserAPI.updateProfile(username: ""))
        }
        try await expectedFailure("PR-4", "reject oversized username") {
            _ = try await client.send(MavioUserAPI.updateProfile(
                username: String(repeating: "x", count: 128)
            ))
        }

        let avatarProfile = try await success("AV-1", "upload PNG avatar") {
            try await client.send(MavioUserAPI.uploadAvatar(onePixelPNG))
        }
        guard avatarProfile.avatar?.isEmpty == false else { throw ExtendedSmokeError.avatarMissing }
        let avatarReload = try await success("AV-3", "reload avatar from profile") {
            try await client.send(MavioUserAPI.me())
        }
        guard avatarReload.avatar?.isEmpty == false else { throw ExtendedSmokeError.avatarMissing }

        let notice = try await success("CR-3", "decode empty credit notice") {
            try await client.send(MavioUserAPI.creditNotice())
        }
        guard notice == nil else { throw ExtendedSmokeError.unexpectedCreditNotice }
        try await expectedFailure("CR-6", "reject unknown credit notice id") {
            _ = try await client.send(MavioUserAPI.markCreditNoticeRead(id: "missing-\(UUID().uuidString)"))
        }

        try await register(invitee)
        let inviter = try await loadPrimaryProfile(using: primaryJWT.token)
        try await expectedFailure("IN-2", "reject own invite redemption") {
            _ = try await client.send(MavioUserAPI.redeemInvite(code: inviter.inviteCode))
        }
        let inviteeToken = try invitee.requireLatestToken()
        await authSession.update(token: inviteeToken)
        try await expectedFailure("PR-4", "reject duplicate username") {
            _ = try await client.send(MavioUserAPI.updateProfile(username: try primary.capturedUsername()))
        }
        let inviteeBefore = try await client.send(MavioUserAPI.me())
        let redeemed = try await success("IN-1", "redeem valid invite") {
            try await client.send(MavioUserAPI.redeemInvite(code: inviter.inviteCode))
        }
        guard redeemed.inviteRedeemed,
              redeemed.creditBalance > inviteeBefore.creditBalance else {
            throw ExtendedSmokeError.inviteRoundTripMismatch
        }
        try await expectedFailure("IN-2", "reject second invite redemption") {
            _ = try await client.send(MavioUserAPI.redeemInvite(code: inviter.inviteCode))
        }
        try await invitee.delete(using: client, authSession: authSession)

        await authSession.update(token: primaryJWT.token)
        try await expectedFailure("EM-2", "reject wrong change-email code") {
            _ = try await client.send(MavioUserAPI.changeEmail(
                email: primary.changedEmail,
                code: wrongVerificationCode
            ))
        }
        let changedEmailProfile = try await success("EM-1", "change email") {
            try await client.send(MavioUserAPI.changeEmail(
                email: primary.changedEmail,
                code: configuration.verificationCode
            ))
        }
        guard changedEmailProfile.email?.lowercased() == primary.changedEmail.lowercased() else {
            throw ExtendedSmokeError.emailRoundTripMismatch
        }
        primary.recordEmailChange(primary.changedEmail)
        let changedEmailJWT = try await success("EM-4", "login with changed email") {
            try await passwordLogin(primary)
        }
        primary.recordToken(changedEmailJWT.token)
        await authSession.update(token: changedEmailJWT.token)

        try await expectedFailure("PW-2", "reject wrong old password hash") {
            _ = try await client.send(MavioUserAPI.changePassword(
                oldPasswordHash: sha256Hex("wrong-old-password"),
                newPasswordHash: primary.resetPasswordHash
            ))
        }
        try await expectedFailure("PW-5", "reject wrong reset code") {
            _ = try await client.send(MavioUserAPI.resetPassword(
                email: primary.currentEmail,
                code: wrongVerificationCode,
                newPasswordHash: primary.resetPasswordHash
            ))
        }
        try await success("VC-3", "request reset code for changed email") {
            _ = try await client.send(MavioVerificationAPI.requestCode(
                email: primary.currentEmail,
                purpose: .resetPassword
            ))
        }
        try await expectedFailure("PW-5", "reject wrong reset code check") {
            _ = try await client.send(MavioUserAPI.checkResetCode(
                email: primary.currentEmail,
                code: wrongVerificationCode
            ))
        }
        try await success("PW-4", "check reset code") {
            _ = try await client.send(MavioUserAPI.checkResetCode(
                email: primary.currentEmail,
                code: configuration.verificationCode
            ))
        }
        try await success("PW-4", "reset password") {
            _ = try await client.send(MavioUserAPI.resetPassword(
                email: primary.currentEmail,
                code: configuration.verificationCode,
                newPasswordHash: primary.resetPasswordHash
            ))
        }
        let oldPasswordHash = primary.currentPasswordHash
        primary.recordPasswordChange(primary.resetPasswordHash)
        try await expectedFailure("PW-4", "reject old password after reset") {
            _ = try await client.send(MavioAuthAPI.signIn(.emailPassword(
                email: primary.currentEmail,
                passwordHash: oldPasswordHash
            )))
        }
        let resetJWT = try await success("PW-4", "login with reset password") {
            try await passwordLogin(primary)
        }
        primary.recordToken(resetJWT.token)
        await authSession.update(token: resetJWT.token)

        try await primary.delete(using: client, authSession: authSession)
    }

    private func register(_ lease: ExtendedAccountLease) async throws {
        _ = try await client.send(
            MavioVerificationAPI.requestCode(email: lease.currentEmail, purpose: .register)
        )
        let jwt = try await client.send(MavioAuthAPI.signIn(.emailRegister(
            email: lease.currentEmail,
            passwordHash: lease.currentPasswordHash,
            code: configuration.verificationCode
        )))
        try validateExtendedBearerToken(jwt)
        lease.recordToken(jwt.token)
        await authSession.update(token: jwt.token)
        try await lease.captureIdentity(using: client)
    }

    private func passwordLogin(_ lease: ExtendedAccountLease) async throws -> JwtDetail {
        let jwt = try await client.send(MavioAuthAPI.signIn(.emailPassword(
            email: lease.currentEmail,
            passwordHash: lease.currentPasswordHash
        )))
        try validateExtendedBearerToken(jwt)
        return jwt
    }

    private func loadPrimaryProfile(using token: String) async throws -> UserView {
        await authSession.update(token: token)
        return try await client.send(MavioUserAPI.me())
    }

    private var wrongVerificationCode: String {
        configuration.verificationCode == "000000" ? "999999" : "000000"
    }

    private var onePixelPNG: Data {
        Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
    }

    private func success<Value>(
        _ id: String,
        _ label: String,
        operation: () async throws -> Value
    ) async throws -> Value {
        lastCase = "\(id) \(label)"
        print("[extended] \(id) \(label) ...", terminator: "")
        fflush(stdout)
        let value = try await operation()
        completedCases.append(id)
        print(" ok")
        return value
    }

    private func expectedFailure(
        _ id: String,
        _ label: String,
        operation: () async throws -> Void
    ) async throws {
        try await success(id, label) {
            do {
                try await operation()
            } catch {
                guard isExpectedClientError(error) else { throw error }
                return
            }
            throw ExtendedSmokeError.expectedClientError(id: id)
        }
    }

    private func expectUnauthorized(
        _ id: String,
        _ label: String,
        operation: () async throws -> Void
    ) async throws {
        try await success(id, label) {
            do {
                try await operation()
            } catch {
                guard isExtendedUnauthorized(error) else { throw error }
                return
            }
            throw ExtendedSmokeError.expectedUnauthorized(id: id)
        }
    }

    private func cleanupAll() async -> [String] {
        var diagnostics: [String] = []
        for lease in [invitee, primary] where !lease.deleted {
            do {
                try await lease.delete(using: client, authSession: authSession)
            } catch {
                diagnostics.append("\(lease.account.logIdentifier): \(extendedDiagnostic(error))")
            }
        }
        return diagnostics
    }
}

final class ExtendedAccountLease: @unchecked Sendable {
    let account: DisposableAccount
    private(set) var currentEmail: String
    private(set) var currentPasswordHash: String
    private(set) var deleted = false
    private(set) var tokens: [String] = []
    private var previousEmails: [String] = []
    private var previousPasswordHashes: [String] = []
    private var userID: String?
    private var username: String?

    init(account: DisposableAccount) {
        self.account = account
        currentEmail = account.email
        currentPasswordHash = account.passwordHash
    }

    var changedEmail: String {
        "changed-\(account.email)"
    }

    var resetPasswordHash: String {
        sha256Hex("mavio-ios-extended-reset-\(account.username)")
    }

    func recordToken(_ token: String) {
        tokens.append(token)
    }

    func requireLatestToken() throws -> String {
        guard let token = tokens.last else { throw ExtendedSmokeError.missingCleanupToken }
        return token
    }

    func recordEmailChange(_ email: String) {
        previousEmails.insert(currentEmail, at: 0)
        currentEmail = email
    }

    func recordPasswordChange(_ passwordHash: String) {
        previousPasswordHashes.insert(currentPasswordHash, at: 0)
        currentPasswordHash = passwordHash
    }

    func captureIdentity(using client: NetworkClient) async throws {
        let profile = try await client.send(MavioUserAPI.me())
        guard profile.email?.lowercased() == currentEmail.lowercased() else {
            throw ExtendedSmokeError.cleanupIdentityMismatch
        }
        userID = profile.id
        username = profile.username
    }

    func capturedUsername() throws -> String {
        guard let username else { throw ExtendedSmokeError.cleanupIdentityMismatch }
        return username
    }

    func delete(
        using client: NetworkClient,
        authSession: ExtendedBearerAuthSession
    ) async throws {
        guard !deleted else { return }
        var lastError: Error = ExtendedSmokeError.missingCleanupToken

        for token in tokens.reversed() {
            do {
                await authSession.update(token: token)
                try await deleteVerified(using: client)
                deleted = true
                return
            } catch {
                lastError = error
            }
        }

        let emails = [currentEmail] + previousEmails
        let passwords = [currentPasswordHash] + previousPasswordHashes
        for email in emails {
            for passwordHash in passwords {
                do {
                    let jwt = try await client.send(MavioAuthAPI.signIn(.emailPassword(
                        email: email,
                        passwordHash: passwordHash
                    )))
                    await authSession.update(token: jwt.token)
                    try await deleteVerified(using: client)
                    deleted = true
                    return
                } catch {
                    lastError = error
                }
            }
        }
        throw lastError
    }

    private func deleteVerified(using client: NetworkClient) async throws {
        let profile = try await client.send(MavioUserAPI.me())
        if let userID {
            guard profile.id == userID else { throw ExtendedSmokeError.cleanupIdentityMismatch }
        } else {
            guard ([currentEmail] + previousEmails).contains(where: {
                      profile.email?.lowercased() == $0.lowercased()
                  }) else {
                throw ExtendedSmokeError.cleanupIdentityMismatch
            }
            userID = profile.id
        }
        _ = try await client.send(MavioUserAPI.deleteAccount())
    }
}

actor ExtendedBearerAuthSession: AuthSessionRefreshing, AuthSessionCurrentAccessTokenProviding {
    private var token: String?

    func update(token: String?) {
        self.token = token
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await currentAccessTokenContext().token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let token, !token.isEmpty else {
            throw NetworkError.invalidRequest(reason: "Extended smoke access token is missing.")
        }
        return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
    }

    func handleRefreshFailure() async {}
}

struct ExtendedSmokeFailure: Error, CustomStringConvertible {
    let lastCase: String
    let underlying: Error
    let cleanupDiagnostics: [String]

    var description: String {
        var fields = [
            "extendedCase=\(lastCase)",
            "error=\(extendedDiagnostic(underlying))"
        ]
        if !cleanupDiagnostics.isEmpty {
            fields.append("cleanupDiagnostics=\(cleanupDiagnostics.joined(separator: " | "))")
        }
        return fields.joined(separator: " ")
    }
}

enum ExtendedSmokeError: Error, CustomStringConvertible {
    case expectedClientError(id: String)
    case expectedUnauthorized(id: String)
    case sessionTopologyMismatch
    case revokedSessionStillListed
    case currentSessionMissing
    case profileRoundTripMismatch
    case avatarMissing
    case unexpectedCreditNotice
    case inviteRoundTripMismatch
    case emailRoundTripMismatch
    case cleanupIdentityMismatch
    case missingCleanupToken
    case emptyToken
    case unexpectedTokenType
    case expiredToken

    var description: String {
        switch self {
        case .expectedClientError(let id): "\(id) unexpectedly succeeded"
        case .expectedUnauthorized(let id): "\(id) unexpectedly remained authorized"
        case .sessionTopologyMismatch: "session topology did not contain one current and one other session"
        case .revokedSessionStillListed: "revoked session remained listed"
        case .currentSessionMissing: "current session was missing"
        case .profileRoundTripMismatch: "full profile fields did not round-trip"
        case .avatarMissing: "avatar URL was missing after upload"
        case .unexpectedCreditNotice: "new account unexpectedly had a credit notice"
        case .inviteRoundTripMismatch: "invite redemption state or balance did not change"
        case .emailRoundTripMismatch: "changed email did not round-trip"
        case .cleanupIdentityMismatch: "cleanup identity verification failed"
        case .missingCleanupToken: "cleanup token was missing"
        case .emptyToken: "JWT token was empty"
        case .unexpectedTokenType: "JWT token type was not bearer"
        case .expiredToken: "JWT expiry was not in the future"
        }
    }
}

private func validateExtendedBearerToken(_ jwt: JwtDetail) throws {
    guard !jwt.token.isEmpty else { throw ExtendedSmokeError.emptyToken }
    guard jwt.tokenType.lowercased() == "bearer" else { throw ExtendedSmokeError.unexpectedTokenType }
    guard jwt.expiresAtUnixSeconds > Int64(Date().timeIntervalSince1970) else {
        throw ExtendedSmokeError.expiredToken
    }
}

private func isExpectedClientError(_ error: Error) -> Bool {
    guard let networkError = error as? NetworkError else { return false }
    switch networkError {
    case .unauthorized:
        return true
    case .backend(_, let statusCode, _), .httpStatus(let statusCode, _):
        return (400..<500).contains(statusCode)
    default:
        return false
    }
}

private func isExtendedUnauthorized(_ error: Error) -> Bool {
    guard case .unauthorized = error as? NetworkError else { return false }
    return true
}

private func extendedDiagnostic(_ error: Error) -> String {
    if let error = error as? ExtendedSmokeError { return error.description }
    if let error = error as? ExtendedSmokeFailure { return error.description }
    if let error = error as? NetworkError { return error.diagnosticSummary }
    return String(describing: type(of: error))
}

private func sha256Hex(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8))
        .map { String(format: "%02x", $0) }
        .joined()
}
