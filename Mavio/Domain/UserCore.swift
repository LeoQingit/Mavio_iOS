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
            return true
        }

        return expiresAt.timeIntervalSinceNow < threshold
    }
}

extension Token: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "Token(tokenPresent=\(!token.isEmpty), expiresAt=\(expiresAt.map { String(describing: $0) } ?? "nil"))"
    }

    public var debugDescription: String { description }
}

actor UserCore {
    public static let shared = UserCore()

    private var token: Token?
    private var user: User?
    private var sessionGenerationValue: UInt64 = 0

    private init() {}

    public func currentToken() -> Token? {
        token
    }

    public func isTokenNearlyExpired() -> Bool {
        token?.nearlyExpired() ?? false
    }

    public func update(token: Token) {
        sessionGenerationValue &+= 1
        self.token = token
    }

    public func update(user: User?) {
        self.user = user
    }

    public func clearSession() {
        sessionGenerationValue &+= 1
        token = nil
        user = nil
    }

    func clearSessionIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
        guard sessionGenerationValue == expectedGeneration else {
            return false
        }

        sessionGenerationValue &+= 1
        token = nil
        user = nil
        return true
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
        return true
    }

    @MainActor
    public func setLoginVC() {
        // Hook the real app login transition here when the full UI module is reattached.
    }
}
