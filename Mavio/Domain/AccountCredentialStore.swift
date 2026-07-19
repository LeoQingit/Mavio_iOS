import Foundation
import Security

protocol AccountCredentialStore: Sendable {
    func load() throws -> Token?
    func save(_ token: Token) throws
    func delete() throws
}

enum AccountCredentialStoreError: Error, Equatable {
    case encodingFailed
    case invalidStoredCredential
    case keychain(OSStatus)
    case credentialRetirementFailed(deleteStatus: OSStatus, invalidationStatus: OSStatus)
}

final class KeychainAccountCredentialStore: AccountCredentialStore, @unchecked Sendable {
    typealias CopyMatching = (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    typealias Update = (CFDictionary, CFDictionary) -> OSStatus
    typealias Add = (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    typealias Delete = (CFDictionary) -> OSStatus

    private static let defaultService = "com.mavio.account-session"
    private static let account = "jwt"

    private let service: String
    private let copyMatching: CopyMatching
    private let updateItem: Update
    private let addItem: Add
    private let deleteItem: Delete

    init(
        service: String = KeychainAccountCredentialStore.defaultService,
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

    func load() throws -> Token? {
        var result: CFTypeRef?
        var query = itemQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        let status = copyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw AccountCredentialStoreError.keychain(status)
        }
        guard let data = result as? Data else {
            throw AccountCredentialStoreError.invalidStoredCredential
        }
        guard !data.isEmpty else {
            return nil
        }
        do {
            return try JSONDecoder().decode(Token.self, from: data)
        } catch {
            throw AccountCredentialStoreError.invalidStoredCredential
        }
    }

    func save(_ token: Token) throws {
        let data: Data
        do {
            data = try JSONEncoder().encode(token)
        } catch {
            throw AccountCredentialStoreError.encodingFailed
        }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let updateStatus = updateItem(itemQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw AccountCredentialStoreError.keychain(updateStatus)
        }

        var addQuery = itemQuery
        attributes.forEach { addQuery[$0.key] = $0.value }
        let addStatus = addItem(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw AccountCredentialStoreError.keychain(addStatus)
        }
    }

    func delete() throws {
        let status = deleteItem(itemQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            let invalidationStatus = updateItem(
                itemQuery as CFDictionary,
                [kSecValueData as String: Data()] as CFDictionary
            )
            guard invalidationStatus == errSecSuccess || invalidationStatus == errSecItemNotFound else {
                throw AccountCredentialStoreError.credentialRetirementFailed(
                    deleteStatus: status,
                    invalidationStatus: invalidationStatus
                )
            }
            return
        }
    }

    private var itemQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: Self.account,
            kSecAttrSynchronizable as String: false
        ]
    }
}

final class InMemoryAccountCredentialStore: AccountCredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: Token?

    init(token: Token? = nil) {
        self.token = token
    }

    func load() throws -> Token? {
        lock.withLock { token }
    }

    func save(_ token: Token) throws {
        lock.withLock { self.token = token }
    }

    func delete() throws {
        lock.withLock { token = nil }
    }
}
