import Foundation

public struct User: Codable, Equatable, Sendable {
    public let id: String

    public init(id: String) {
        self.id = id
    }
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
            return false
        }

        return expiresAt.timeIntervalSinceNow < threshold
    }
}

public actor UserCore {
    public static let shared = UserCore()

    private var token: Token?
    private var user: User?

    private init() {}

    public func currentToken() -> Token? {
        token
    }

    public func isTokenNearlyExpired() -> Bool {
        token?.nearlyExpired() ?? false
    }

    public func update(token: Token) {
        self.token = token
    }

    public func update(user: User?) {
        self.user = user
    }

    public func clearSession() {
        token = nil
        user = nil
    }

    @MainActor
    public func setLoginVC() {
        // Hook the real app login transition here when the full UI module is reattached.
    }
}
