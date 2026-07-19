import XCTest
@_spi(AuthSessionRefreshLoading) @testable import MavioNetwork
@testable import Mavio

final class UserCoreAccountStateTests: XCTestCase {
    func testNonthrowingRefreshFailurePublishesCredentialIntegrityFailureAndPreservesSession() async throws {
        let original = Token(token: "original")
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        let expectedError = AccountCredentialStoreError.credentialRetirementFailed(
            deleteStatus: errSecInteractionNotAllowed,
            invalidationStatus: errSecAuthFailed
        )
        store.deleteError = expectedError
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")
        let notification = expectation(description: "credential integrity failure")
        let observer = NotificationCenter.default.addObserver(
            forName: UserCore.credentialIntegrityFailureNotification,
            object: nil,
            queue: nil
        ) { value in
            XCTAssertNil(value.userInfo, "Integrity notifications must not contain credential data")
            notification.fulfill()
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        await coordinator.handleRefreshFailure()
        await fulfillment(of: [notification], timeout: 1)

        let observedError = await userCore.credentialIntegrityFailure()
        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(observedError, expectedError)
        XCTAssertEqual(currentToken, original)
        XCTAssertEqual(try store.load(), original)
        XCTAssertFalse(loginRequired)
    }

    func testThrowingAuthAdmissionDistinguishesCancellation() async {
        let coordinator = makeCoordinator(userCore: UserCore(), refreshedToken: "unused")
        coordinator.close()

        await XCTAssertThrowsErrorAsync({
            _ = try await MavioAPIClient.beginAuthSessionCommitAdmission(using: coordinator)
        }) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testThrowingAuthAdmissionSurfacesCredentialRetirementFailure() async throws {
        let original = Token(token: "original")
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        let expectedError = AccountCredentialStoreError.credentialRetirementFailed(
            deleteStatus: errSecInteractionNotAllowed,
            invalidationStatus: errSecAuthFailed
        )
        store.deleteError = expectedError
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")

        await XCTAssertThrowsErrorAsync({
            _ = try await MavioAPIClient.beginAuthSessionCommitAdmission(using: coordinator)
        }) { error in
            XCTAssertEqual(error as? AccountCredentialStoreError, expectedError)
        }

        let observedError = await userCore.credentialIntegrityFailure()
        let currentToken = await userCore.currentToken()
        XCTAssertEqual(observedError, expectedError)
        XCTAssertEqual(currentToken, original)
        XCTAssertEqual(try store.load(), original)
    }

    func testLegacyClearEntrypointsDeleteDurableCredentialWithoutLeavingAnOrphan() async throws {
        for operation in LegacyClearOperation.allCases {
            let original = Token(token: "original")
            let store = ControllableCredentialStore(token: original)
            let userCore = UserCore(credentialStore: store)
            _ = try await userCore.restoreCredential()

            await operation.perform(on: userCore)

            let currentToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertEqual(store.deleteCount, 1, operation.name)
            XCTAssertNil(try store.load(), operation.name)
            XCTAssertNil(currentToken, operation.name)
            XCTAssertEqual(loginRequired, operation.requiresLogin, operation.name)
        }
    }

    func testLegacyClearEntrypointsPreserveSessionAndPublishIntegrityFailureWhenDeleteFails() async throws {
        for operation in LegacyClearOperation.allCases {
            let original = Token(token: "original")
            let store = ControllableCredentialStore(token: original)
            let userCore = UserCore(credentialStore: store)
            _ = try await userCore.restoreCredential()
            let generation = await userCore.sessionGeneration()
            let expectedError = AccountCredentialStoreError.credentialRetirementFailed(
                deleteStatus: errSecInteractionNotAllowed,
                invalidationStatus: errSecAuthFailed
            )
            store.deleteError = expectedError

            await operation.perform(on: userCore)

            let currentToken = await userCore.currentToken()
            let currentGeneration = await userCore.sessionGeneration()
            let loginRequired = await userCore.loginRequired()
            let observedError = await userCore.credentialIntegrityFailure()
            XCTAssertEqual(currentToken, original, operation.name)
            XCTAssertEqual(currentGeneration, generation, operation.name)
            XCTAssertFalse(loginRequired, operation.name)
            XCTAssertEqual(observedError, expectedError, operation.name)
            XCTAssertEqual(try store.load(), original, operation.name)
        }
    }

    func testLoginSaveFailurePublishesNoToken() async throws {
        let store = ControllableCredentialStore()
        store.saveError = .keychain(errSecInteractionNotAllowed)
        let userCore = UserCore(credentialStore: store)
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")
        let generation = try await coordinator.beginAuthSessionCommit()

        let committed = await coordinator.commitAuthSession(
            jwt("new-login"),
            expectedSessionGeneration: generation
        )

        let currentToken = await userCore.currentToken()
        XCTAssertFalse(committed)
        XCTAssertNil(currentToken)
        XCTAssertNil(try store.load())
    }

    func testRefreshSaveFailurePreservesMemoryCredentialAndLifecycleIdentity() async throws {
        let original = Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800))
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        await userCore.update(user: User(id: "user-1"))
        let identityBeforeRefresh = await userCore.currentIdentity()
        let storeGenerationBeforeRefresh = await userCore.sessionGeneration()
        store.saveError = .keychain(errSecInteractionNotAllowed)
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "replacement")

        await XCTAssertThrowsErrorAsync({
            _ = try await coordinator.accessToken(policy: .forceRefresh)
        }) { error in
            if let flightError = error as? TokenRefreshFlightError {
                XCTAssertTrue(flightError.underlying is AccountCredentialStoreError)
                guard case .commit = flightError.stage else {
                    return XCTFail("Credential storage failure must remain a commit-stage failure")
                }
            } else {
                XCTAssertTrue(error is AccountCredentialStoreError)
            }
        }

        let currentToken = await userCore.currentToken()
        let storeGenerationAfterRefresh = await userCore.sessionGeneration()
        let identityAfterRefresh = await userCore.currentIdentity()
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(currentToken, original)
        XCTAssertEqual(try store.load(), original)
        XCTAssertEqual(storeGenerationAfterRefresh, storeGenerationBeforeRefresh)
        XCTAssertEqual(identityAfterRefresh, identityBeforeRefresh)
        XCTAssertFalse(loginRequired)
    }

    func testSuccessfulRefreshKeepsLifecycleGenerationStable() async throws {
        let original = Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800))
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        await userCore.update(user: User(id: "user-1"))
        let currentIdentity = await userCore.currentIdentity()
        let identityBeforeRefresh = try XCTUnwrap(currentIdentity)
        let storeGenerationBeforeRefresh = await userCore.sessionGeneration()
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "replacement")

        _ = try await coordinator.accessToken(policy: .forceRefresh)

        let currentToken = await userCore.currentToken()
        let storeGenerationAfterRefresh = await userCore.sessionGeneration()
        let identityAfterRefresh = await userCore.currentIdentity()
        XCTAssertEqual(currentToken?.token, "replacement")
        XCTAssertEqual(try store.load()?.token, "replacement")
        XCTAssertEqual(storeGenerationAfterRefresh, storeGenerationBeforeRefresh + 1)
        XCTAssertEqual(identityAfterRefresh?.generation, identityBeforeRefresh.generation)
    }

    func testRetirementDeletesCredentialBeforeClearingSession() async throws {
        let original = Token(token: "original")
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")

        let capturedRetirement = try await coordinator.retireSessionForSignOut()
        let retirement = try XCTUnwrap(capturedRetirement)

        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        let lifecycleGeneration = await userCore.accountLifecycleGeneration()
        XCTAssertEqual(store.deleteCount, 1)
        XCTAssertNil(try store.load())
        XCTAssertNil(currentToken)
        XCTAssertTrue(loginRequired)
        XCTAssertEqual(retirement.accountLifecycleGeneration, lifecycleGeneration)
    }

    func testRetirementDeleteFailurePreservesCurrentSession() async throws {
        let original = Token(token: "original")
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        store.deleteError = .credentialRetirementFailed(
            deleteStatus: errSecInteractionNotAllowed,
            invalidationStatus: errSecInteractionNotAllowed
        )
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")

        await XCTAssertThrowsErrorAsync {
            _ = try await coordinator.retireSessionForSignOut()
        }

        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(currentToken, original)
        XCTAssertEqual(try store.load(), original)
        XCTAssertFalse(loginRequired)
    }

    func testTerminalRetirementIntegrityFailureIsSurfacedByConcreteCoordinatorPath() async throws {
        let original = Token(token: "original")
        let store = ControllableCredentialStore(token: original)
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        let generationBeforeFailure = await userCore.sessionGeneration()
        let expectedError = AccountCredentialStoreError.credentialRetirementFailed(
            deleteStatus: errSecInteractionNotAllowed,
            invalidationStatus: errSecAuthFailed
        )
        store.deleteError = expectedError
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")

        await XCTAssertThrowsErrorAsync({
            try await coordinator.handleRefreshFailureSurfacingCredentialIntegrityError()
        }) { error in
            XCTAssertEqual(error as? AccountCredentialStoreError, expectedError)
            XCTAssertFalse(error is NetworkError)
        }

        let currentToken = await userCore.currentToken()
        let generationAfterFailure = await userCore.sessionGeneration()
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(currentToken, original)
        XCTAssertEqual(generationAfterFailure, generationBeforeFailure)
        XCTAssertFalse(loginRequired)
        XCTAssertEqual(try store.load(), original)
    }

    func testRetirementReasonIsEmittedWhenLoginWasAlreadyRequired() async throws {
        let userCore = UserCore()
        await userCore.update(token: Token(token: "original-secret"))
        await userCore.setLoginVC()
        let generationBeforeRetirement = await userCore.accountLifecycleGeneration()
        let reasonExpectation = expectation(description: "retirement reason")
        let observer = NotificationCenter.default.addObserver(
            forName: UserCore.loginRequiredNotification,
            object: nil,
            queue: nil
        ) { notification in
            XCTAssertEqual(
                notification.userInfo?[UserCore.sessionChangeReasonNotificationValueKey] as? String,
                UserSessionChangeReason.logout.rawValue
            )
            XCTAssertEqual(
                notification.userInfo?[UserCore.accountLifecycleGenerationNotificationValueKey]
                    as? UInt64,
                generationBeforeRetirement + 1
            )
            XCTAssertEqual(
                Set(notification.userInfo?.keys.compactMap { $0 as? String } ?? []),
                [
                    UserCore.loginRequiredNotificationValueKey,
                    UserCore.sessionChangeReasonNotificationValueKey,
                    UserCore.accountLifecycleGenerationNotificationValueKey
                ]
            )
            XCTAssertFalse(String(describing: notification.userInfo).contains("original-secret"))
            reasonExpectation.fulfill()
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        _ = try await userCore.retireSession(reason: .logout)

        await fulfillment(of: [reasonExpectation], timeout: 1)
    }

    func testLoginRequiredNotificationWithoutReasonStillCarriesLifecycleGenerationAndNoSecret() async {
        let userCore = UserCore()
        await userCore.update(token: Token(token: "secret-token"))
        let generation = await userCore.accountLifecycleGeneration()
        let notificationExpectation = expectation(description: "login required")
        let observer = NotificationCenter.default.addObserver(
            forName: UserCore.loginRequiredNotification,
            object: nil,
            queue: nil
        ) { notification in
            XCTAssertEqual(
                notification.userInfo?[UserCore.accountLifecycleGenerationNotificationValueKey]
                    as? UInt64,
                generation + 1
            )
            XCTAssertEqual(
                Set(notification.userInfo?.keys.compactMap { $0 as? String } ?? []),
                [
                    UserCore.loginRequiredNotificationValueKey,
                    UserCore.accountLifecycleGenerationNotificationValueKey
                ]
            )
            XCTAssertFalse(String(describing: notification.userInfo).contains("secret-token"))
            notificationExpectation.fulfill()
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        await userCore.setLoginVC()

        await fulfillment(of: [notificationExpectation], timeout: 1)
    }

    func testSupersededLoginCannotWriteCredential() async throws {
        let store = ControllableCredentialStore()
        let userCore = UserCore(credentialStore: store)
        let coordinator = makeCoordinator(userCore: userCore, refreshedToken: "unused")
        let staleGeneration = try await coordinator.beginAuthSessionCommit()
        let currentGeneration = try await coordinator.beginAuthSessionCommit()

        let staleCommitted = await coordinator.commitAuthSession(
            jwt("stale"),
            expectedSessionGeneration: staleGeneration
        )
        let currentCommitted = await coordinator.commitAuthSession(
            jwt("current"),
            expectedSessionGeneration: currentGeneration
        )

        XCTAssertFalse(staleCommitted)
        XCTAssertTrue(currentCommitted)
        XCTAssertEqual(store.saveCount, 1)
        XCTAssertEqual(try store.load()?.token, "current")
    }

    private func makeCoordinator(
        userCore: UserCore,
        refreshedToken: String
    ) -> AppAuthSessionCoordinator {
        let refreshedJWT = jwt(refreshedToken)
        return AppAuthSessionCoordinator(userCore: userCore) {
            refreshedJWT
        }
    }

    private func jwt(_ token: String) -> JwtDetail {
        JwtDetail(token: token, tokenType: "Bearer", expiresAtUnixSeconds: 4_102_444_800)
    }
}

private enum LegacyClearOperation: CaseIterable {
    case clearSession
    case clearSessionAndRequireLogin
    case setLoginVC

    var name: String { String(describing: self) }

    var requiresLogin: Bool {
        self != .clearSession
    }

    func perform(on userCore: UserCore) async {
        switch self {
        case .clearSession:
            await userCore.clearSession()
        case .clearSessionAndRequireLogin:
            await userCore.clearSessionAndRequireLogin()
        case .setLoginVC:
            await userCore.setLoginVC()
        }
    }
}

private func XCTAssertThrowsErrorAsync<T>(
    _ expression: () async throws -> T,
    _ errorHandler: (Error) -> Void = { _ in },
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("Expected expression to throw", file: file, line: line)
    } catch {
        errorHandler(error)
    }
}

private final class ControllableCredentialStore: AccountCredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: Token?
    private var saveCountValue = 0
    private var deleteCountValue = 0
    private var saveErrorValue: AccountCredentialStoreError?
    private var deleteErrorValue: AccountCredentialStoreError?

    init(token: Token? = nil) {
        self.token = token
    }

    var saveError: AccountCredentialStoreError? {
        get { lock.withLock { saveErrorValue } }
        set { lock.withLock { saveErrorValue = newValue } }
    }

    var deleteError: AccountCredentialStoreError? {
        get { lock.withLock { deleteErrorValue } }
        set { lock.withLock { deleteErrorValue = newValue } }
    }

    var saveCount: Int { lock.withLock { saveCountValue } }
    var deleteCount: Int { lock.withLock { deleteCountValue } }

    func load() throws -> Token? {
        lock.withLock { token }
    }

    func save(_ token: Token) throws {
        try lock.withLock {
            if let saveErrorValue {
                throw saveErrorValue
            }
            saveCountValue += 1
            self.token = token
        }
    }

    func delete() throws {
        try lock.withLock {
            deleteCountValue += 1
            if let deleteErrorValue {
                throw deleteErrorValue
            }
            token = nil
        }
    }
}
