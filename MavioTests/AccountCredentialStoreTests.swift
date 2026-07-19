import XCTest
@testable import Mavio

final class AccountCredentialStoreTests: XCTestCase {
    func testSaveAddsDeviceOnlyNonsynchronizableItemWithoutAccessGroupAndLoadReadsIt() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()
        let token = Token(token: "test-jwt", expiresAt: Date(timeIntervalSince1970: 4_102_444_800))

        try store.save(token)
        XCTAssertEqual(try store.load(), token)

        let updateQuery = try XCTUnwrap(keychain.updateQueries.first)
        assertCanonicalItemQuery(updateQuery, service: keychain.service)
        let addQuery = try XCTUnwrap(keychain.addQueries.first)
        assertCanonicalItemQuery(addQuery, service: keychain.service)
        XCTAssertEqual(addQuery[kSecAttrAccessible as String] as? String,
                       kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        XCTAssertNotNil(addQuery[kSecValueData as String] as? Data)
        let readQuery = try XCTUnwrap(keychain.copyQueries.first)
        assertCanonicalItemQuery(readQuery, service: keychain.service)
        XCTAssertEqual(readQuery[kSecReturnData as String] as? Bool, true)
        XCTAssertEqual(readQuery[kSecMatchLimit as String] as? String, kSecMatchLimitOne as String)
    }

    func testSaveUpdatesExistingItemWithoutAddingAnotherItem() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()
        try store.save(Token(token: "old"))
        keychain.resetQueries()

        let replacement = Token(token: "replacement")
        try store.save(replacement)

        XCTAssertEqual(try store.load(), replacement)
        XCTAssertEqual(keychain.updateQueries.count, 1)
        XCTAssertTrue(keychain.addQueries.isEmpty)
        XCTAssertEqual(
            keychain.updateAttributes.first?[kSecAttrAccessible as String] as? String,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String
        )
    }

    func testFailedUpdatePreservesExistingItem() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()
        let original = Token(token: "old")
        try store.save(original)
        keychain.updateStatus = errSecInteractionNotAllowed

        XCTAssertThrowsError(try store.save(Token(token: "replacement"))) { error in
            XCTAssertEqual(error as? AccountCredentialStoreError, .keychain(errSecInteractionNotAllowed))
        }

        keychain.updateStatus = nil
        XCTAssertEqual(try store.load(), original)
        XCTAssertEqual(keychain.addQueries.count, 1)
    }

    func testMissingItemLoadsNilAndDeleteSucceeds() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()

        XCTAssertNil(try store.load())
        XCTAssertNoThrow(try store.delete())

        assertCanonicalItemQuery(try XCTUnwrap(keychain.copyQueries.first), service: keychain.service)
        assertCanonicalItemQuery(try XCTUnwrap(keychain.deleteQueries.first), service: keychain.service)
    }

    func testDeleteRemovesExistingItem() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()
        try store.save(Token(token: "old"))
        keychain.resetQueries()

        try store.delete()

        XCTAssertNil(try store.load())
        XCTAssertEqual(keychain.deleteQueries.count, 1)
        XCTAssertTrue(keychain.updateQueries.isEmpty)
    }

    func testRawDeleteFailureCanonicallyInvalidatesSameItem() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()
        try store.save(Token(token: "old"))
        keychain.resetQueries()
        keychain.deleteStatus = errSecInteractionNotAllowed

        try store.delete()

        XCTAssertNil(try store.load())
        XCTAssertEqual(keychain.deleteQueries.count, 1)
        let invalidation = try XCTUnwrap(keychain.updateAttributes.first)
        XCTAssertEqual(invalidation[kSecValueData as String] as? Data, Data())
    }

    func testDeleteAndInvalidationFailureThrowsIntegrityErrorAndLeavesOldItemLoadable() throws {
        let keychain = TestKeychain()
        let store = keychain.makeStore()
        let original = Token(token: "old")
        try store.save(original)
        keychain.deleteStatus = errSecInteractionNotAllowed
        keychain.updateStatus = errSecAuthFailed

        XCTAssertThrowsError(try store.delete()) { error in
            XCTAssertEqual(
                error as? AccountCredentialStoreError,
                .credentialRetirementFailed(
                    deleteStatus: errSecInteractionNotAllowed,
                    invalidationStatus: errSecAuthFailed
                )
            )
        }

        keychain.updateStatus = nil
        XCTAssertEqual(try store.load(), original)
    }

    private func assertCanonicalItemQuery(
        _ query: [String: Any],
        service: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(query[kSecClass as String] as? String, kSecClassGenericPassword as String, file: file, line: line)
        XCTAssertEqual(query[kSecAttrService as String] as? String, service, file: file, line: line)
        XCTAssertEqual(query[kSecAttrAccount as String] as? String, "jwt", file: file, line: line)
        XCTAssertEqual(query[kSecAttrSynchronizable as String] as? Bool, false, file: file, line: line)
        XCTAssertNil(query[kSecAttrAccessGroup as String], file: file, line: line)
    }
}

private final class TestKeychain {
    let service = "MavioTests.\(UUID().uuidString)"
    var updateStatus: OSStatus?
    var deleteStatus: OSStatus?
    private var item: [String: Any]?
    private(set) var copyQueries: [[String: Any]] = []
    private(set) var updateQueries: [[String: Any]] = []
    private(set) var updateAttributes: [[String: Any]] = []
    private(set) var addQueries: [[String: Any]] = []
    private(set) var deleteQueries: [[String: Any]] = []

    func makeStore() -> KeychainAccountCredentialStore {
        KeychainAccountCredentialStore(
            service: service,
            copyMatching: copyMatching,
            updateItem: update,
            addItem: add,
            deleteItem: delete
        )
    }

    func resetQueries() {
        copyQueries = []
        updateQueries = []
        updateAttributes = []
        addQueries = []
        deleteQueries = []
    }

    private func copyMatching(
        _ query: CFDictionary,
        _ result: UnsafeMutablePointer<CFTypeRef?>?
    ) -> OSStatus {
        copyQueries.append(dictionary(query))
        guard let item, let data = item[kSecValueData as String] as? Data else {
            return errSecItemNotFound
        }
        result?.pointee = data as CFData
        return errSecSuccess
    }

    private func update(_ query: CFDictionary, _ attributes: CFDictionary) -> OSStatus {
        updateQueries.append(dictionary(query))
        let attributes = dictionary(attributes)
        updateAttributes.append(attributes)
        if let updateStatus { return updateStatus }
        guard item != nil else { return errSecItemNotFound }
        attributes.forEach { item?[$0.key] = $0.value }
        return errSecSuccess
    }

    private func add(_ query: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        let query = dictionary(query)
        addQueries.append(query)
        item = query
        return errSecSuccess
    }

    private func delete(_ query: CFDictionary) -> OSStatus {
        deleteQueries.append(dictionary(query))
        if let deleteStatus { return deleteStatus }
        guard item != nil else { return errSecItemNotFound }
        item = nil
        return errSecSuccess
    }

    private func dictionary(_ value: CFDictionary) -> [String: Any] {
        value as NSDictionary as? [String: Any] ?? [:]
    }
}
