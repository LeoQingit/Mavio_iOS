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
}

extension Token: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "Token(tokenPresent=\(!token.isEmpty), expiresAt=\(expiresAt.map { String(describing: $0) } ?? "nil"))"
    }

    public var debugDescription: String { description }
}

actor UserCore {
    public static let shared = UserCore()
    public static let loginRequiredNotification = Notification.Name("Mavio.UserCore.loginRequired")
    public static let loginRequiredNotificationValueKey = "loginRequired"

    private var token: Token?
    private var user: User?
    private var sessionGenerationValue: UInt64 = 0
    private var loginRequiredValue = false
    private var userSessionGenerationValue: UInt64 = 0

    init() {}

    public func currentToken() -> Token? {
        token
    }

    func currentUser() -> User? {
        user
    }

    func currentTokenSnapshot() -> CurrentTokenSnapshot {
        CurrentTokenSnapshot(token: token, sessionGeneration: sessionGenerationValue, loginRequired: loginRequiredValue)
    }

    func currentIdentity() -> UserSessionIdentity? {
        guard let user else { return nil }
        return UserSessionIdentity(userID: user.id, generation: userSessionGenerationValue)
    }

    public func isTokenNearlyExpired() -> Bool {
        token?.nearlyExpired() ?? false
    }

    public func update(token: Token) {
        sessionGenerationValue &+= 1
        self.token = token
        setLoginRequired(false)
    }

    public func update(user: User?) {
        if self.user?.id != user?.id {
            userSessionGenerationValue &+= 1
        }
        self.user = user
    }

    public func clearSession() {
        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(false)
    }

    public func clearSessionAndRequireLogin() {
        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(true)
    }

    func retireSession() -> RetiredUserSession {
        let retiredToken = token
        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(true)
        return RetiredUserSession(token: retiredToken, sessionGeneration: sessionGenerationValue)
    }

    func retireSession(
        authorization: AppAuthSessionCommitAuthorization
    ) -> RetiredUserSession? {
        guard authorization.enterWriteBoundary() else {
            return nil
        }
        return retireSession()
    }

    func clearSessionIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        clearSessionIfSessionGenerationReturningCurrentGeneration(expectedGeneration) != nil
    }

    func clearSessionIfSessionGenerationReturningCurrentGeneration(_ expectedGeneration: UInt64) -> UInt64? {
        guard sessionGenerationValue == expectedGeneration else {
            return nil
        }

        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(false)
        return sessionGenerationValue
    }

    func clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(_ expectedGeneration: UInt64) -> UInt64? {
        guard sessionGenerationValue == expectedGeneration else {
            return nil
        }
        guard token != nil || user != nil || !loginRequiredValue else {
            return nil
        }

        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(true)
        return sessionGenerationValue
    }

    func clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
        _ expectedGeneration: UInt64,
        terminalAdmitted: Bool,
        isWriteAuthorized: @Sendable () -> Bool
    ) -> UInt64? {
        guard terminalAdmitted || isWriteAuthorized() else {
            return nil
        }
        return clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(expectedGeneration)
    }

    func sessionGeneration() -> UInt64 {
        sessionGenerationValue
    }

    func updateTokenIfSessionGeneration(token: Token, expectedGeneration: UInt64) -> Bool {
        updateTokenIfSessionGenerationReturningCurrentGeneration(
            token: token,
            expectedGeneration: expectedGeneration
        ) != nil
    }

    func updateTokenIfSessionGenerationReturningCurrentGeneration(
        token: Token,
        expectedGeneration: UInt64
    ) -> UInt64? {
        guard sessionGenerationValue == expectedGeneration else {
            return nil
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
    ) -> Bool {
        guard sessionGenerationValue == expectedGeneration,
              authorization.enterLoginCommitWriteBoundary() else {
            return false
        }

        sessionGenerationValue &+= 1
        self.token = token
        setLoginRequired(false)
        return true
    }

    public func loginRequired() -> Bool {
        loginRequiredValue
    }

    public func setLoginVC() {
        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(true)
    }

    func setLoginVCIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        guard sessionGenerationValue == expectedGeneration else {
            return false
        }
        sessionGenerationValue &+= 1
        userSessionGenerationValue &+= 1
        token = nil
        user = nil
        setLoginRequired(true)
        return true
    }

    func sessionRequiresLoginIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        sessionGenerationValue == expectedGeneration && token == nil && loginRequiredValue
    }

    private func setLoginRequired(_ required: Bool) {
        guard loginRequiredValue != required else {
            return
        }
        loginRequiredValue = required
        NotificationCenter.default.post(
            name: Self.loginRequiredNotification,
            object: nil,
            userInfo: [Self.loginRequiredNotificationValueKey: required]
        )
    }
}
