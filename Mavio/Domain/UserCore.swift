import Foundation

public struct User: Codable, Equatable, Sendable {
    public let id: String

    public init(id: String) {
        self.id = id
    }
}

struct UserSessionIdentity: Equatable, Sendable {
    let userID: String
    let generation: UInt64
}

public struct Token: Codable, Equatable, Sendable {
    public let token: String
    public let expiresAt: Date?

    public init(token: String, expiresAt: Date? = nil) {
        self.token = token
        self.expiresAt = expiresAt
    }

    public func nearlyExpired(threshold: TimeInterval = 300) -> Bool {
        guard let expiresAt else {
            return true
        }

        return expiresAt.timeIntervalSinceNow < threshold
    }
}

struct CurrentTokenSnapshot: Sendable {
    let token: Token?
    let sessionGeneration: UInt64
    let loginRequired: Bool
}

struct RetiredUserSession: Sendable {
    let token: Token?
    let sessionGeneration: UInt64
    let accountLifecycleGeneration: UInt64
}

enum UserSessionChangeReason: String, Sendable {
    case logout
    case deletion
    case terminalInvalidation
    case superseded
}

extension Token: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "Token(tokenPresent=\(!token.isEmpty), expiresAt=\(expiresAt.map { String(describing: $0) } ?? "nil"))"
    }

    public var debugDescription: String { description }
}

actor UserCore {
    public static let shared = UserCore(credentialStore: KeychainAccountCredentialStore())
    public static let loginRequiredNotification = Notification.Name("Mavio.UserCore.loginRequired")
    public static let credentialIntegrityFailureNotification = Notification.Name(
        "Mavio.UserCore.credentialIntegrityFailure"
    )
    public static let loginRequiredNotificationValueKey = "loginRequired"
    public static let sessionChangeReasonNotificationValueKey = "sessionChangeReason"
    public static let accountLifecycleGenerationNotificationValueKey =
        "accountLifecycleGeneration"

    private let credentialStore: any AccountCredentialStore
    private var token: Token?
    private var tokenIsDurable = false
    private var snapshot: CurrentUserSnapshot?
    private var fixtureUser: User?
    private var sessionGenerationValue: UInt64 = 0
    private var loginRequiredValue = false
    private var accountLifecycleGenerationValue: UInt64 = 0
    private var credentialIntegrityFailureValue: AccountCredentialStoreError?

    init(credentialStore: any AccountCredentialStore = InMemoryAccountCredentialStore()) {
        self.credentialStore = credentialStore
    }

    @discardableResult
    func restoreCredential() throws -> Token? {
        let restoredToken = try credentialStore.load()
        sessionGenerationValue &+= 1
        accountLifecycleGenerationValue &+= 1
        token = restoredToken
        tokenIsDurable = restoredToken != nil
        snapshot = nil
        fixtureUser = nil
        credentialIntegrityFailureValue = nil
        setLoginRequired(false)
        return restoredToken
    }

    public func currentToken() -> Token? {
        token
    }

    func currentUser() -> User? {
        snapshot.map { User(id: $0.id) } ?? fixtureUser
    }

    func currentSnapshot() -> CurrentUserSnapshot? {
        snapshot
    }

    func currentTokenSnapshot() -> CurrentTokenSnapshot {
        CurrentTokenSnapshot(token: token, sessionGeneration: sessionGenerationValue, loginRequired: loginRequiredValue)
    }

    func currentIdentity() -> UserSessionIdentity? {
        guard let user = currentUser() else { return nil }
        return UserSessionIdentity(userID: user.id, generation: accountLifecycleGenerationValue)
    }

    public func isTokenNearlyExpired() -> Bool {
        token?.nearlyExpired() ?? false
    }

    public func update(token: Token) {
        sessionGenerationValue &+= 1
        self.token = token
        tokenIsDurable = false
        setLoginRequired(false)
    }

    public func update(user: User?) {
        if currentUser()?.id != user?.id {
            accountLifecycleGenerationValue &+= 1
        }
        snapshot = nil
        fixtureUser = user
    }

    func update(
        snapshot: CurrentUserSnapshot,
        expectedAccountLifecycleGeneration: UInt64
    ) -> Bool {
        guard token != nil,
              !loginRequiredValue,
              accountLifecycleGenerationValue == expectedAccountLifecycleGeneration,
              self.snapshot?.id == nil || self.snapshot?.id == snapshot.id else {
            return false
        }
        self.snapshot = snapshot
        fixtureUser = nil
        return true
    }

    func accountLifecycleGeneration() -> UInt64 {
        accountLifecycleGenerationValue
    }

    func authenticatedAccountLifecycleGeneration() -> UInt64? {
        guard token != nil, !loginRequiredValue else { return nil }
        return accountLifecycleGenerationValue
    }

    public func clearSession() {
        guard retireDurableCredentialIfPossible() else { return }
        transitionToSignedOut(requiringLogin: false)
    }

    public func clearSessionAndRequireLogin() {
        guard retireDurableCredentialIfPossible() else { return }
        transitionToSignedOut(requiringLogin: true)
    }

    func retireSession(reason: UserSessionChangeReason = .logout) throws -> RetiredUserSession {
        let retiredToken = token
        try retireDurableCredential()
        transitionToSignedOut(requiringLogin: true, reason: reason)
        return RetiredUserSession(
            token: retiredToken,
            sessionGeneration: sessionGenerationValue,
            accountLifecycleGeneration: accountLifecycleGenerationValue
        )
    }

    func retireSession(
        authorization: AppAuthSessionCommitAuthorization,
        reason: UserSessionChangeReason
    ) throws -> RetiredUserSession? {
        guard authorization.enterWriteBoundary() else {
            return nil
        }
        return try retireSession(reason: reason)
    }

    func clearSessionIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        clearSessionIfSessionGenerationReturningCurrentGeneration(expectedGeneration) != nil
    }

    func clearSessionIfSessionGenerationReturningCurrentGeneration(_ expectedGeneration: UInt64) -> UInt64? {
        guard sessionGenerationValue == expectedGeneration else {
            return nil
        }

        guard retireDurableCredentialIfPossible() else { return nil }
        transitionToSignedOut(requiringLogin: false)
        return sessionGenerationValue
    }

    func clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
        _ expectedGeneration: UInt64
    ) throws -> UInt64? {
        guard sessionGenerationValue == expectedGeneration else {
            return nil
        }
        guard token != nil || currentUser() != nil || !loginRequiredValue else {
            return nil
        }

        try retireDurableCredential()
        transitionToSignedOut(requiringLogin: true, reason: .terminalInvalidation)
        return sessionGenerationValue
    }

    func clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
        _ expectedGeneration: UInt64,
        terminalAdmitted: Bool,
        isWriteAuthorized: @Sendable () -> Bool
    ) throws -> UInt64? {
        guard terminalAdmitted || isWriteAuthorized() else {
            return nil
        }
        return try clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(expectedGeneration)
    }

    func sessionGeneration() -> UInt64 {
        sessionGenerationValue
    }

    func updateTokenIfSessionGeneration(token: Token, expectedGeneration: UInt64) -> Bool {
        guard sessionGenerationValue == expectedGeneration else {
            return false
        }
        sessionGenerationValue &+= 1
        self.token = token
        tokenIsDurable = false
        setLoginRequired(false)
        return true
    }

    func updateTokenIfSessionGenerationReturningCurrentGeneration(
        token: Token,
        expectedGeneration: UInt64
    ) throws -> UInt64? {
        guard sessionGenerationValue == expectedGeneration else {
            return nil
        }

        if tokenIsDurable {
            try credentialStore.save(token)
            credentialIntegrityFailureValue = nil
        }
        sessionGenerationValue &+= 1
        self.token = token
        setLoginRequired(false)
        return sessionGenerationValue
    }

    func updateTokenIfSessionGeneration(
        token: Token,
        expectedGeneration: UInt64,
        authorization: AppAuthSessionCommitAuthorization
    ) throws -> Bool {
        guard sessionGenerationValue == expectedGeneration,
              authorization.enterLoginCommitWriteBoundary() else {
            return false
        }

        try credentialStore.save(token)
        credentialIntegrityFailureValue = nil
        sessionGenerationValue &+= 1
        self.token = token
        tokenIsDurable = true
        setLoginRequired(false)
        return true
    }

    public func loginRequired() -> Bool {
        loginRequiredValue
    }

    func credentialIntegrityFailure() -> AccountCredentialStoreError? {
        credentialIntegrityFailureValue
    }

    public func setLoginVC() {
        guard retireDurableCredentialIfPossible() else { return }
        transitionToSignedOut(requiringLogin: true)
    }

    func setLoginVCIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        guard sessionGenerationValue == expectedGeneration else {
            return false
        }
        guard retireDurableCredentialIfPossible() else { return false }
        transitionToSignedOut(requiringLogin: true)
        return true
    }

    func sessionRequiresLoginIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        sessionGenerationValue == expectedGeneration && token == nil && loginRequiredValue
    }

    private func setLoginRequired(
        _ required: Bool,
        reason: UserSessionChangeReason? = nil
    ) {
        let changed = loginRequiredValue != required
        guard changed || reason != nil else {
            return
        }
        loginRequiredValue = required
        var userInfo: [String: Any] = [
            Self.loginRequiredNotificationValueKey: required,
            Self.accountLifecycleGenerationNotificationValueKey:
                accountLifecycleGenerationValue
        ]
        if let reason {
            userInfo[Self.sessionChangeReasonNotificationValueKey] = reason.rawValue
        }
        NotificationCenter.default.post(
            name: Self.loginRequiredNotification,
            object: nil,
            userInfo: userInfo
        )
    }

    private func transitionToSignedOut(
        requiringLogin: Bool,
        reason: UserSessionChangeReason? = nil
    ) {
        sessionGenerationValue &+= 1
        accountLifecycleGenerationValue &+= 1
        token = nil
        tokenIsDurable = false
        snapshot = nil
        fixtureUser = nil
        setLoginRequired(requiringLogin, reason: reason)
    }

    private func retireDurableCredentialIfPossible() -> Bool {
        do {
            try retireDurableCredential()
            return true
        } catch {
            return false
        }
    }

    private func retireDurableCredential() throws {
        guard tokenIsDurable else { return }
        do {
            try credentialStore.delete()
            credentialIntegrityFailureValue = nil
        } catch {
            if let integrityError = error as? AccountCredentialStoreError {
                credentialIntegrityFailureValue = integrityError
                NotificationCenter.default.post(
                    name: Self.credentialIntegrityFailureNotification,
                    object: nil
                )
            }
            throw error
        }
    }
}
