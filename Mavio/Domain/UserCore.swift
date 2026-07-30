import Foundation
import Security

protocol AccountCredentialRestoreSuppressing: Sendable {
    func isRestoreSuppressed() throws -> Bool
    func suppressRestore() throws
    func clearRestoreSuppression() throws
}

enum AccountCredentialRestoreSuppressionError: Error {
    case unavailable
}

final class RedundantAccountCredentialRestoreSuppression:
    AccountCredentialRestoreSuppressing, @unchecked Sendable {
    private let primary: any AccountCredentialRestoreSuppressing
    private let fallback: any AccountCredentialRestoreSuppressing

    init(
        primary: any AccountCredentialRestoreSuppressing,
        fallback: any AccountCredentialRestoreSuppressing
    ) {
        self.primary = primary
        self.fallback = fallback
    }

    func isRestoreSuppressed() throws -> Bool {
        let primaryResult = Result { try primary.isRestoreSuppressed() }
        let fallbackResult = Result { try fallback.isRestoreSuppressed() }
        if primaryResult.value == true || fallbackResult.value == true {
            return true
        }
        guard primaryResult.value != nil, fallbackResult.value != nil else {
            throw AccountCredentialRestoreSuppressionError.unavailable
        }
        return false
    }

    func suppressRestore() throws {
        let primaryResult = Result { try primary.suppressRestore() }
        let fallbackResult = Result { try fallback.suppressRestore() }
        guard primaryResult.isSuccess || fallbackResult.isSuccess else {
            throw AccountCredentialRestoreSuppressionError.unavailable
        }
    }

    func clearRestoreSuppression() throws {
        let primaryResult = Result { try primary.clearRestoreSuppression() }
        let fallbackResult = Result { try fallback.clearRestoreSuppression() }
        guard primaryResult.isSuccess, fallbackResult.isSuccess else {
            throw AccountCredentialRestoreSuppressionError.unavailable
        }
    }
}

final class KeychainAccountCredentialRestoreSuppression:
    AccountCredentialRestoreSuppressing, @unchecked Sendable {
    typealias CopyMatching = (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    typealias Update = (CFDictionary, CFDictionary) -> OSStatus
    typealias Add = (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    typealias Delete = (CFDictionary) -> OSStatus

    private let service: String
    private let copyMatching: CopyMatching
    private let updateItem: Update
    private let addItem: Add
    private let deleteItem: Delete

    init(
        service: String = "com.mavio.account-credential-retirement-fence",
        copyMatching: @escaping CopyMatching = SecItemCopyMatching,
        updateItem: @escaping Update = SecItemUpdate,
        addItem: @escaping Add = SecItemAdd,
        deleteItem: @escaping Delete = SecItemDelete
    ) {
        self.service = service
        self.copyMatching = copyMatching
        self.updateItem = updateItem
        self.addItem = addItem
        self.deleteItem = deleteItem
    }

    func isRestoreSuppressed() throws -> Bool {
        let status = copyMatching(itemQuery as CFDictionary, nil)
        if status == errSecItemNotFound { return false }
        guard status == errSecSuccess else {
            throw AccountCredentialStoreError.keychain(status)
        }
        return true
    }

    func suppressRestore() throws {
        let value = [kSecValueData as String: Data([1])]
        let updateStatus = updateItem(itemQuery as CFDictionary, value as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw AccountCredentialStoreError.keychain(updateStatus)
        }
        var query = itemQuery
        value.forEach { query[$0.key] = $0.value }
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = addItem(query as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw AccountCredentialStoreError.keychain(addStatus)
        }
    }

    func clearRestoreSuppression() throws {
        let status = deleteItem(itemQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AccountCredentialStoreError.keychain(status)
        }
    }

    private var itemQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "pending",
            kSecAttrSynchronizable as String: false
        ]
    }
}

private extension Result {
    var value: Success? {
        guard case .success(let value) = self else { return nil }
        return value
    }

    var isSuccess: Bool { value != nil }
}

final class InMemoryAccountCredentialRestoreSuppression: AccountCredentialRestoreSuppressing,
    @unchecked Sendable {
    private let lock = NSLock()
    private var isSuppressed = false

    func isRestoreSuppressed() -> Bool {
        lock.withLock { isSuppressed }
    }

    func suppressRestore() {
        lock.withLock { isSuppressed = true }
    }

    func clearRestoreSuppression() {
        lock.withLock { isSuppressed = false }
    }
}

final class FileAccountCredentialRestoreSuppression: AccountCredentialRestoreSuppressing,
    @unchecked Sendable {
    private let fileURL: URL
    private let fileManager: FileManager
    private let lock = NSLock()

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let support = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        fileURL = support
            .appendingPathComponent("Mavio", isDirectory: true)
            .appendingPathComponent("credential-retirement-pending")
    }

    func isRestoreSuppressed() -> Bool {
        lock.withLock { fileManager.fileExists(atPath: fileURL.path) }
    }

    func suppressRestore() throws {
        try lock.withLock {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data().write(to: fileURL, options: .atomic)
        }
    }

    func clearRestoreSuppression() throws {
        try lock.withLock {
            guard fileManager.fileExists(atPath: fileURL.path) else { return }
            try fileManager.removeItem(at: fileURL)
        }
    }
}

public struct User: Codable, Equatable, Sendable {
    public let id: String

    public init(id: String) {
        self.id = id
    }
}

struct UserSessionIdentity: Equatable, Hashable, Sendable {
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

enum DeletedSessionRetirementResult: Equatable, Sendable {
    case stale
    case complete
    case durabilityPending
}

extension Token: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "Token(tokenPresent=\(!token.isEmpty), expiresAt=\(expiresAt.map { String(describing: $0) } ?? "nil"))"
    }

    public var debugDescription: String { description }
}

actor UserCore {
    public static let shared = UserCore(
        credentialStore: KeychainAccountCredentialStore(),
        restoreSuppression: RedundantAccountCredentialRestoreSuppression(
            primary: FileAccountCredentialRestoreSuppression(),
            fallback: KeychainAccountCredentialRestoreSuppression()
        )
    )
    public static let loginRequiredNotification = Notification.Name("Mavio.UserCore.loginRequired")
    public static let credentialIntegrityFailureNotification = Notification.Name(
        "Mavio.UserCore.credentialIntegrityFailure"
    )
    public static let loginRequiredNotificationValueKey = "loginRequired"
    public static let sessionChangeReasonNotificationValueKey = "sessionChangeReason"
    public static let accountLifecycleGenerationNotificationValueKey =
        "accountLifecycleGeneration"

    private let credentialStore: any AccountCredentialStore
    private let restoreSuppression: any AccountCredentialRestoreSuppressing
    private var token: Token?
    private var tokenIsDurable = false
    private var snapshot: CurrentUserSnapshot?
    private var fixtureUser: User?
    private var sessionGenerationValue: UInt64 = 0
    private var loginRequiredValue = false
    private var accountLifecycleGenerationValue: UInt64 = 0
    private var accountDeletionIdentity: UserSessionIdentity?
    private var credentialRetirementPendingValue = false
    private var credentialIntegrityFailureValue: AccountCredentialStoreError?

    init(
        credentialStore: any AccountCredentialStore = InMemoryAccountCredentialStore(),
        restoreSuppression: any AccountCredentialRestoreSuppressing =
            InMemoryAccountCredentialRestoreSuppression()
    ) {
        self.credentialStore = credentialStore
        self.restoreSuppression = restoreSuppression
    }

    @discardableResult
    func restoreCredential() throws -> Token? {
        let mustRetireCredential: Bool
        if credentialRetirementPendingValue {
            mustRetireCredential = true
        } else {
            mustRetireCredential = try restoreSuppression.isRestoreSuppressed()
        }
        if mustRetireCredential {
            do {
                try credentialStore.delete()
                try restoreSuppression.clearRestoreSuppression()
                credentialRetirementPendingValue = false
            } catch {
                transitionToSignedOut(requiringLogin: true)
                throw error
            }
        }
        let restoredToken = try credentialStore.load()
        sessionGenerationValue &+= 1
        accountLifecycleGenerationValue &+= 1
        token = restoredToken
        tokenIsDurable = restoredToken != nil
        snapshot = nil
        fixtureUser = nil
        accountDeletionIdentity = nil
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

    func currentAccountWriteIdentity() -> UserSessionIdentity? {
        guard let identity = currentIdentity() else { return nil }
        return accountDeletionIdentity == identity ? nil : identity
    }

    func beginAccountDeletion() -> UserSessionIdentity? {
        admitAccountDeletion(expectedIdentity: nil)
    }

    func beginAccountDeletion(expectedIdentity: UserSessionIdentity) -> UserSessionIdentity? {
        admitAccountDeletion(expectedIdentity: expectedIdentity)
    }

    private func admitAccountDeletion(
        expectedIdentity: UserSessionIdentity?
    ) -> UserSessionIdentity? {
        guard let identity = currentIdentity(),
              expectedIdentity == nil || identity == expectedIdentity,
              token != nil,
              !loginRequiredValue,
              accountDeletionIdentity != identity else {
            return nil
        }
        accountDeletionIdentity = identity
        return identity
    }

    func cancelAccountDeletionIfCurrent(_ identity: UserSessionIdentity) -> Bool {
        guard currentIdentity() == identity, accountDeletionIdentity == identity else {
            return false
        }
        accountDeletionIdentity = nil
        return true
    }

    func retireDeletedSessionIfCurrent(
        _ identity: UserSessionIdentity
    ) -> DeletedSessionRetirementResult {
        guard currentIdentity() == identity, accountDeletionIdentity == identity else {
            return .stale
        }

        let suppressionWasRecorded: Bool
        do {
            try restoreSuppression.suppressRestore()
            suppressionWasRecorded = true
        } catch {
            suppressionWasRecorded = false
        }

        let credentialWasRetired: Bool
        do {
            try retireDurableCredential()
            credentialWasRetired = true
        } catch {
            credentialWasRetired = false
        }
        if credentialWasRetired, suppressionWasRecorded {
            do {
                try restoreSuppression.clearRestoreSuppression()
            } catch {
                // A fence left behind is fail-closed and will re-retire the empty slot.
            }
        }

        credentialRetirementPendingValue = !suppressionWasRecorded && !credentialWasRetired
        transitionToSignedOut(requiringLogin: true, reason: .deletion)
        return credentialRetirementPendingValue ? .durabilityPending : .complete
    }

    func retryPendingDeletedCredentialRetirement() -> Bool {
        guard credentialRetirementPendingValue else { return true }

        let suppressionWasRecorded: Bool
        do {
            try restoreSuppression.suppressRestore()
            suppressionWasRecorded = true
        } catch {
            suppressionWasRecorded = false
        }

        let credentialWasRetired: Bool
        do {
            try credentialStore.delete()
            credentialIntegrityFailureValue = nil
            credentialWasRetired = true
        } catch {
            credentialWasRetired = false
        }
        guard suppressionWasRecorded || credentialWasRetired else { return false }

        if suppressionWasRecorded, credentialWasRetired {
            do {
                try restoreSuppression.clearRestoreSuppression()
            } catch {
                // The redundant fence remains durable and fail-closed.
            }
        }
        credentialRetirementPendingValue = false
        return true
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
            accountDeletionIdentity = nil
        }
        snapshot = nil
        fixtureUser = user
    }

    func update(
        snapshot: CurrentUserSnapshot,
        expectedAccountLifecycleGeneration: UInt64
    ) -> Bool {
        guard !Task.isCancelled,
              token != nil,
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

        let mustRetireCredential: Bool
        if credentialRetirementPendingValue {
            mustRetireCredential = true
        } else {
            mustRetireCredential = try restoreSuppression.isRestoreSuppressed()
        }
        if mustRetireCredential {
            try credentialStore.delete()
        }
        try credentialStore.save(token)
        try restoreSuppression.clearRestoreSuppression()
        credentialRetirementPendingValue = false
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
        accountDeletionIdentity = nil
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
