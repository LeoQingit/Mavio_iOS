import MavioNetwork
import XCTest
@testable import Mavio

#if DEBUG
final class AutomationAuthenticationFixtureTests: XCTestCase {
    @MainActor
    func testCompositionNetworkCommitsIntoItsOwnedUserCore() async throws {
        let credentialStore = InMemoryAccountCredentialStore()
        let composition = AutomationAuthenticationComposition(
            registrationAccountState: nil,
            credentialStore: credentialStore,
            restoreSuppression: InMemoryAccountCredentialRestoreSuppression()
        )

        let generation = try await composition.network.beginAuthSessionCommit()
        let jwt = try await composition.network.signIn(
            .emailPassword(
                email: AutomationAuthenticationFixture.email,
                passwordHash: "e6a7156730f7af5b1b92995695010c877e9abe0c5eee9668fb82fa1f18866da8"
            )
        )
        let committed = await composition.network.commitAuthSession(jwt, generation)
        let snapshot = await composition.userCore.currentTokenSnapshot()

        XCTAssertTrue(committed)
        XCTAssertEqual(snapshot.token?.token, jwt.token)
        XCTAssertEqual(try credentialStore.load()?.token, jwt.token)
    }

    func testAnalysisSessionRootIsIsolatedUnderApplicationSupport() {
        let applicationSupport = URL(fileURLWithPath: "/Application Support")

        XCTAssertEqual(
            AutomationAuthenticationFixture.analysisSessionRootURL(
                applicationSupportURL: applicationSupport
            ),
            applicationSupport
                .appendingPathComponent("Mavio", isDirectory: true)
                .appendingPathComponent("Automation", isDirectory: true)
                .appendingPathComponent("AnalysisSessions", isDirectory: true)
        )
    }

    func testAnalysisSessionResetRemovesOnlyAutomationRoot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let automationRoot = root
            .appendingPathComponent("Automation", isDirectory: true)
            .appendingPathComponent("AnalysisSessions", isDirectory: true)
        let productionRoot = root
            .appendingPathComponent("AnalysisSessions", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: automationRoot,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: productionRoot,
            withIntermediateDirectories: true
        )

        try AutomationAuthenticationFixture.resetAnalysisSessions(
            rootURL: automationRoot,
            fileManager: .default
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: automationRoot.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: productionRoot.path))
    }

    func testFixedAccountAuthenticatesAndCommitsDurableTokenThroughCoordinator() async throws {
        let credentialStore = InMemoryAccountCredentialStore()
        let userCore = UserCore(credentialStore: credentialStore)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let adapter = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator
        )

        let generation = try await adapter.beginAuthSessionCommit()
        let jwt = try await adapter.signIn(
            .emailPassword(
                email: AutomationAuthenticationFixture.email,
                passwordHash: "e6a7156730f7af5b1b92995695010c877e9abe0c5eee9668fb82fa1f18866da8"
            )
        )

        let committed = await adapter.commitAuthSession(jwt, generation)
        XCTAssertTrue(committed)
        XCTAssertEqual(try credentialStore.load()?.token, jwt.token)
    }

    func testFixtureRejectsAnyOtherCredentialHashAsUnauthorizedHTTPStatus() async {
        let userCore = UserCore()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let adapter = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator
        )

        do {
            _ = try await adapter.signIn(
                .emailPassword(
                    email: AutomationAuthenticationFixture.email,
                    passwordHash: "not-the-fixture-hash"
                )
            )
            XCTFail("Expected the local fixture to reject an unmatched hash")
        } catch let error as NetworkError {
            guard case let .httpStatus(statusCode, body) = error else {
                return XCTFail("Expected HTTP status failure, got \(error)")
            }
            XCTAssertEqual(statusCode, 401)
            XCTAssertTrue(body.isEmpty)
            XCTAssertEqual(body.originalByteCount, 0)
            XCTAssertFalse(body.isTruncated)
        } catch {
            XCTFail("Expected NetworkError, got \(error)")
        }
    }

    func testRegistrationAccountIsCreatedOnlyAfterMatchingCodeAndPendingEmail() async throws {
        let credentialStore = InMemoryAccountCredentialStore()
        let userCore = UserCore(credentialStore: credentialStore)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let accountState = AutomationRegistrationAccountState()
        let adapter = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator,
            registrationAccountState: accountState
        )
        let email = "automation.registration@example.invalid"

        do {
            _ = try await accountState.loadCurrentUser()
            XCTFail("Expected the local registration account to start empty")
        } catch AutomationAuthenticationFixture.Failure.unsupportedOperation {
        } catch {
            XCTFail("Expected empty local account state, got \(error)")
        }

        try await adapter.requestCode(email, .register)
        let generation = try await adapter.beginAuthSessionCommit()
        let jwt = try await adapter.signIn(
            .emailRegister(
                email: email,
                passwordHash: "registration-password-hash",
                code: "037941"
            )
        )

        let committed = await adapter.commitAuthSession(jwt, generation)
        XCTAssertTrue(committed)
        XCTAssertEqual(try credentialStore.load()?.token, jwt.token)
        let user = try await accountState.loadCurrentUser()
        XCTAssertEqual(user.email, email)
        XCTAssertEqual(user.username, "Automation Registrant")
    }

    func testRegisteredAccountRedeemsReferralThroughFixtureAdapter() async throws {
        let userCore = UserCore()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let accountState = AutomationRegistrationAccountState()
        let adapter = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator,
            registrationAccountState: accountState
        )
        let email = "automation.registration@example.invalid"

        try await adapter.requestCode(email, .register)
        _ = try await adapter.signIn(
            .emailRegister(
                email: email,
                passwordHash: "registration-password-hash",
                code: "037941"
            )
        )

        let redeemed = try await adapter.redeemInvite("friend42")

        XCTAssertTrue(redeemed.inviteRedeemed)
        XCTAssertEqual(redeemed.creditBalance, 110)
        let persisted = try await accountState.loadCurrentUser()
        XCTAssertEqual(persisted, redeemed)
    }

    func testRegisteredAccountReplacesPasswordAfterMatchingResetCode() async throws {
        let userCore = UserCore()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let accountState = AutomationRegistrationAccountState()
        let adapter = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator,
            registrationAccountState: accountState
        )
        let email = "automation.registration@example.invalid"

        try await adapter.requestCode(email, .register)
        _ = try await adapter.signIn(
            .emailRegister(
                email: email,
                passwordHash: "old-password-hash",
                code: "037941"
            )
        )
        try await adapter.requestCode(email, .resetPassword)
        try await adapter.resetPassword(email, "037941", "new-password-hash")

        do {
            _ = try await adapter.signIn(
                .emailPassword(email: email, passwordHash: "old-password-hash")
            )
            XCTFail("Expected the old password hash to be rejected after reset")
        } catch let error as NetworkError {
            guard case let .httpStatus(statusCode, _) = error else {
                return XCTFail("Expected HTTP status failure, got \(error)")
            }
            XCTAssertEqual(statusCode, 401)
        }

        let jwt = try await adapter.signIn(
            .emailPassword(email: email, passwordHash: "new-password-hash")
        )
        XCTAssertEqual(jwt, AutomationAuthenticationFixture.jwt)
    }

    func testWrongResetCodePreservesPendingResetAndCurrentPasswordUntilMatchingCode()
        async throws
    {
        let userCore = UserCore()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            AutomationAuthenticationFixture.jwt
        }
        let accountState = AutomationRegistrationAccountState()
        let adapter = AutomationAuthenticationFixture.networkAdapter(
            userCore: userCore,
            coordinator: coordinator,
            registrationAccountState: accountState
        )
        let email = "automation.registration@example.invalid"

        try await adapter.requestCode(email, .register)
        _ = try await adapter.signIn(
            .emailRegister(
                email: email,
                passwordHash: "old-password-hash",
                code: "037941"
            )
        )
        try await adapter.requestCode(email, .resetPassword)

        do {
            try await adapter.checkResetCode(email, "000000")
            XCTFail("Expected the wrong reset code check to be rejected")
        } catch let error as NetworkError {
            guard case let .backend(backend, statusCode, _) = error else {
                return XCTFail("Expected backend failure, got \(error)")
            }
            XCTAssertEqual(backend.msg, "Invalid verification code.")
            XCTAssertEqual(statusCode, 400)
        }
        try await adapter.checkResetCode(email, "037941")

        do {
            try await adapter.resetPassword(email, "000000", "rejected-password-hash")
            XCTFail("Expected the wrong reset code to be rejected")
        } catch let error as NetworkError {
            guard case let .backend(backend, statusCode, body) = error else {
                return XCTFail("Expected backend failure, got \(error)")
            }
            XCTAssertEqual(backend.code, "InvalidVerificationCode")
            XCTAssertNil(backend.detail)
            XCTAssertEqual(backend.msg, "")
            XCTAssertEqual(statusCode, 400)
            XCTAssertTrue(body.isEmpty)
        }

        let oldPasswordJWT = try await adapter.signIn(
            .emailPassword(email: email, passwordHash: "old-password-hash")
        )
        XCTAssertEqual(oldPasswordJWT, AutomationAuthenticationFixture.jwt)

        try await adapter.resetPassword(email, "037941", "new-password-hash")

        do {
            try await adapter.resetPassword(email, "037941", "second-password-hash")
            XCTFail("Expected the consumed reset to reject a second replacement")
        } catch AutomationAuthenticationFixture.Failure.unsupportedOperation {
        }

        let newPasswordJWT = try await adapter.signIn(
            .emailPassword(email: email, passwordHash: "new-password-hash")
        )
        XCTAssertEqual(newPasswordJWT, AutomationAuthenticationFixture.jwt)

        do {
            _ = try await adapter.signIn(
                .emailPassword(email: email, passwordHash: "second-password-hash")
            )
            XCTFail("Expected the second password hash to be rejected")
        } catch let error as NetworkError {
            guard case let .httpStatus(statusCode, _) = error else {
                return XCTFail("Expected HTTP status failure, got \(error)")
            }
            XCTAssertEqual(statusCode, 401)
        }
    }
}
#endif
