import CryptoKit
import Foundation
@_spi(AuthSessionRefreshLoading) @testable import MavioNetwork
@testable import Mavio
import XCTest

final class RealBackendCleanupRecoveryTests: XCTestCase {
    func testCleanupRestoresTokenReloadsAndVerifiesIdentityBeforeDelete() async throws {
        let account = DisposableRealBackendAccount.make(
            now: Date(timeIntervalSince1970: 1_700_000_000),
            uuid: UUID(uuidString: "018F6F24-0000-7000-8000-000000000001")!
        )
        let profile = UserView(
            id: "server-generated-user-id",
            username: "server-generated-username",
            email: account.email,
            appleLinked: false,
            hasPassword: true,
            creditBalance: 0,
            inviteCode: "INVITE",
            createdAt: "2026-07-28T00:00:00Z",
            updatedAt: "2026-07-28T00:00:00Z"
        )
        let probe = RealBackendCleanupRecoveryProbe(profile: profile)

        do {
            _ = try await probe.firstProfileFetch()
            XCTFail("The first post-registration profile fetch must fail in this fixture.")
        } catch RealBackendCleanupRecoveryProbe.Failure.firstProfileFetch {
            // Registration returned a token, but its first profile fetch failed.
        }

        try await restoreVerifiedDisposableAccountForCleanup(
            cleanupToken: "registration-token",
            email: account.email,
            restoreToken: { await probe.restore(token: $0) },
            loadCurrentUser: { await probe.cleanupProfileFetch() },
            deleteVerifiedAccount: { email, userID in
                await probe.delete(email: email, userID: userID)
            }
        )

        let snapshot = await probe.snapshot()
        XCTAssertEqual(snapshot.restoredTokens, ["registration-token"])
        XCTAssertEqual(snapshot.profileFetchCount, 2)
        XCTAssertEqual(snapshot.deletes, [
            .init(email: account.email, userID: "server-generated-user-id")
        ])
    }
}

final class RealBackendLifecycleTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()

        guard ProcessInfo.processInfo.environment["MAVIO_RUN_REAL_BACKEND_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run real backend lifecycle tests.")
        }
    }

    func testEmailRegistrationSessionProfileCreditsRefreshAndDeleteLifecycle() async throws {
        let configuration = try RealBackendConfiguration.load()
        let context = try RealBackendLifecycleContext.make(configuration: configuration)
        defer { context.invalidateAndCancel() }
        let account = DisposableRealBackendAccount.make()
        var cleanupToken: String?
        var step = "created test context"

        do {
            step = "requesting verification code"
            _ = try await context.client.send(
                MavioVerificationAPI.requestCode(email: account.email, purpose: .register)
            )

            step = "registering email account"
            let signIn = try await context.client.send(
                MavioAuthAPI.signIn(.emailRegister(
                    email: account.email,
                    passwordHash: account.passwordHash,
                    code: configuration.verificationCode
                ))
            )
            try validateBearerToken(signIn)

            cleanupToken = signIn.token
            await context.authSession.update(token: signIn.token)

            step = "loading registered profile"
            let profile = try await context.client.send(MavioUserAPI.me())
            try verifyDisposableAccountIdentity(profile, email: account.email, userID: profile.id)

            step = "listing credits"
            _ = try await context.client.send(MavioUserAPI.listCredits())

            step = "refreshing session"
            let refreshedSession = try await context.client.send(MavioAuthAPI.refreshSession())
            try validateBearerToken(refreshedSession)

            cleanupToken = refreshedSession.token
            await context.authSession.update(token: refreshedSession.token)

            step = "running concurrent protected reads"
            try await assertConcurrentProtectedReadsSucceed(
                with: context.client,
                email: account.email,
                userID: profile.id
            )

            step = "listing sessions"
            let sessions = try await context.client.send(MavioAuthAPI.listSessions())
            guard sessions.contains(where: \.current) else {
                throw RealBackendLifecycleError.currentSessionMissing
            }

            step = "deleting verified disposable account"
            try await deleteVerifiedDisposableAccount(
                with: context.client,
                email: account.email,
                userID: profile.id
            )
            cleanupToken = nil
        } catch {
            XCTFail(diagnosticMessage(
                "Real backend lifecycle failed at step '\(step)': \(safeDiagnosticDescription(for: error))",
                configuration: configuration,
                account: account
            ))

            if let cleanupToken {
                do {
                    try await restoreVerifiedDisposableAccountForCleanup(
                        cleanupToken: cleanupToken,
                        email: account.email,
                        restoreToken: {
                            await context.authSession.update(token: $0)
                        },
                        loadCurrentUser: {
                            try await context.client.send(MavioUserAPI.me())
                        },
                        deleteVerifiedAccount: { email, userID in
                            try await deleteVerifiedDisposableAccount(
                                with: context.client,
                                email: email,
                                userID: userID
                            )
                        }
                    )
                } catch {
                    XCTFail(diagnosticMessage(
                        "Failed to clean up verified disposable account: \(safeDiagnosticDescription(for: error))",
                        configuration: configuration,
                        account: account
                    ))
                }
            }
            throw error
        }
    }
}

final class RealBackendAutoRefreshTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()

        guard ProcessInfo.processInfo.environment["MAVIO_RUN_REAL_BACKEND_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run real backend auth tests.")
        }
    }

    func testProactiveRefreshFreshTokenSingleFlightAndReuse() async throws {
        let configuration = try RealBackendConfiguration.load()
        let recorder = RealBackendEventRecorder()
        let context = try RealBackendCoordinatedContext.make(
            configuration: configuration,
            logger: recorder
        )
        defer { context.invalidateAndCancel() }
        let lease = RealBackendAccountLease(account: .make())

        do {
            lease.recordRegisteredUser(
                try await context.register(lease.account, configuration: configuration)
            )

            try await context.setLocalExpiry(Date().addingTimeInterval(60))
            recorder.reset()
            _ = try await context.client.send(MavioUserAPI.me())
            XCTAssertEqual(recorder.refreshRequestCount, 1, "RF-1 must refresh once.")

            recorder.reset()
            _ = try await context.client.send(MavioUserAPI.me())
            XCTAssertEqual(recorder.refreshRequestCount, 0, "RF-5 must reuse the refreshed session.")

            try await context.setLocalExpiry(Date().addingTimeInterval(-10))
            recorder.reset()
            _ = try await context.client.send(MavioUserAPI.me())
            XCTAssertEqual(recorder.refreshRequestCount, 1, "RF-2 must refresh an expired local token.")

            try await context.setLocalExpiry(Date().addingTimeInterval(3_600))
            let freshSnapshot = await context.userCore.currentTokenSnapshot()
            recorder.reset()
            _ = try await context.client.send(MavioUserAPI.me())
            let unchangedSnapshot = await context.userCore.currentTokenSnapshot()
            XCTAssertEqual(recorder.refreshRequestCount, 0, "RF-3 must not refresh a fresh token.")
            XCTAssertEqual(unchangedSnapshot.token, freshSnapshot.token)
            XCTAssertEqual(unchangedSnapshot.sessionGeneration, freshSnapshot.sessionGeneration)

            try await context.setLocalExpiry(Date().addingTimeInterval(60))
            recorder.reset()
            try await withThrowingTaskGroup(of: Void.self) { group in
                for _ in 0..<8 {
                    group.addTask {
                        _ = try await context.client.send(MavioUserAPI.me())
                    }
                }
                try await group.waitForAll()
            }
            XCTAssertEqual(recorder.refreshRequestCount, 1, "RF-4 concurrent reads must share one refresh.")

            try await lease.cleanup(configuration: configuration)
        } catch {
            try? await lease.cleanup(configuration: configuration)
            XCTFail("Real backend auto-refresh lifecycle failed: \(safeDiagnosticDescription(for: error))")
            throw error
        }
    }
}

final class RealBackendForcedLogoutReloginTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()

        guard ProcessInfo.processInfo.environment["MAVIO_RUN_REAL_BACKEND_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run real backend auth tests.")
        }
    }

    func testInvalidatedSessionsForceLogoutAndCanRelogin() async throws {
        let configuration = try RealBackendConfiguration.load()
        let context = try RealBackendCoordinatedContext.make(configuration: configuration)
        defer { context.invalidateAndCancel() }
        let invalidator = try RealBackendLifecycleContext.make(configuration: configuration)
        defer { invalidator.invalidateAndCancel() }
        let lease = RealBackendAccountLease(account: .make())
        var recoveryLease: RealBackendAccountLease?
        var step = "register account"

        do {
            lease.recordRegisteredUser(
                try await context.register(lease.account, configuration: configuration)
            )

            step = "IV-1 create invalidator session"
            let secondSession = try await invalidator.client.send(
                MavioAuthAPI.signIn(.emailPassword(
                    email: lease.email,
                    passwordHash: lease.passwordHash
                ))
            )
            await invalidator.authSession.update(token: secondSession.token)
            let replacementPasswordHash = lease.account.replacementPasswordHash
            step = "IV-1 change password"
            _ = try await invalidator.client.send(MavioUserAPI.changePassword(
                oldPasswordHash: lease.passwordHash,
                newPasswordHash: replacementPasswordHash
            ))
            lease.recordPasswordChange(replacementPasswordHash)
            step = "IV-1 assert terminal invalidation"
            try await assertTerminalInvalidation(context: context, label: "IV-1 password change")
            step = "IV-1 re-login"
            try await context.signIn(email: lease.email, passwordHash: lease.passwordHash)
            _ = try await context.client.send(MavioUserAPI.me())

            step = "IV-2 sign out current token"
            await invalidator.authSession.update(token: try await context.currentToken())
            _ = try await invalidator.client.send(MavioAuthAPI.signOut())
            step = "IV-2 assert terminal invalidation"
            try await assertTerminalInvalidation(context: context, label: "IV-2 sign out")
            step = "IV-2 re-login"
            try await context.signIn(email: lease.email, passwordHash: lease.passwordHash)
            _ = try await context.client.send(MavioUserAPI.me())

            step = "IV-3 create revoker session"
            let revokerSession = try await invalidator.client.send(
                MavioAuthAPI.signIn(.emailPassword(
                    email: lease.email,
                    passwordHash: lease.passwordHash
                ))
            )
            await invalidator.authSession.update(token: revokerSession.token)
            step = "IV-3 list sessions"
            let sessions = try await invalidator.client.send(MavioAuthAPI.listSessions())
            let otherSessions = sessions.filter { !$0.current }
            guard !otherSessions.isEmpty else {
                throw RealBackendLifecycleError.otherSessionMissing
            }
            for session in otherSessions {
                step = "IV-3 revoke other session"
                _ = try await invalidator.client.send(try MavioAuthAPI.revokeSession(id: session.id))
            }
            step = "IV-3 assert terminal invalidation"
            try await assertTerminalInvalidation(context: context, label: "IV-3 revoke session")
            step = "IV-3 re-login"
            try await context.signIn(email: lease.email, passwordHash: lease.passwordHash)
            _ = try await context.client.send(MavioUserAPI.me())

            step = "IV-5 replace token"
            await invalidator.authSession.update(token: "not-a-valid-jwt")
            try await assertTypedUnauthorized(using: invalidator.client, label: "XC-2 malformed token")
            try await context.replaceCurrentToken(with: "not-a-valid-jwt")
            step = "IV-5 assert terminal invalidation"
            try await assertTerminalInvalidation(context: context, label: "IV-5 malformed token")
            step = "IV-5 re-login"
            try await context.signIn(email: lease.email, passwordHash: lease.passwordHash)
            _ = try await context.client.send(MavioUserAPI.me())

            step = "IV-4 delete account"
            await invalidator.authSession.update(token: try await context.currentToken())
            _ = try await invalidator.client.send(MavioUserAPI.deleteAccount())
            lease.markDeleted()
            step = "IV-4 assert terminal invalidation"
            try await assertTerminalInvalidation(context: context, label: "IV-4 account deletion")

            step = "IV-4 register recovery account"
            let newLease = RealBackendAccountLease(account: .make())
            recoveryLease = newLease
            let recoveryProfile = try await context.register(
                newLease.account,
                configuration: configuration
            )
            newLease.recordRegisteredUser(recoveryProfile)
            try verifyDisposableAccountIdentity(
                try await context.client.send(MavioUserAPI.me()),
                email: newLease.account.email,
                userID: recoveryProfile.id
            )
            try await newLease.cleanup(configuration: configuration)
            recoveryLease = nil
        } catch {
            try? await recoveryLease?.cleanup(configuration: configuration)
            try? await lease.cleanup(configuration: configuration)
            XCTFail("Real backend forced-logout lifecycle failed at \(step): \(safeDiagnosticDescription(for: error))")
            throw error
        }
    }

    private func assertTerminalInvalidation(
        context: RealBackendCoordinatedContext,
        label: String
    ) async throws {
        let notification = expectation(
            forNotification: UserCore.loginRequiredNotification,
            object: nil
        ) { notification in
            notification.userInfo?[UserCore.loginRequiredNotificationValueKey] as? Bool == true
                && notification.userInfo?[UserCore.sessionChangeReasonNotificationValueKey] as? String
                    == UserSessionChangeReason.terminalInvalidation.rawValue
        }

        do {
            _ = try await context.client.send(MavioUserAPI.me())
            XCTFail("\(label) unexpectedly remained authorized.")
            throw RealBackendLifecycleError.expectedUnauthorized
        } catch is CancellationError {
            // Terminal refresh failure retires the request scope, so the original caller may
            // observe cancellation after the coordinator has published loginRequired.
        } catch let error as RealBackendLifecycleError {
            throw error
        } catch {
            try verifyTypedUnauthorized(error)
        }

        await fulfillment(of: [notification], timeout: 5)
        let snapshot = await context.userCore.currentTokenSnapshot()
        XCTAssertNil(snapshot.token, "\(label) must clear the current token.")
        XCTAssertTrue(snapshot.loginRequired, "\(label) must require login.")
    }

    private func assertTypedUnauthorized(
        using client: MavioNetwork.NetworkClient,
        label: String
    ) async throws {
        do {
            _ = try await client.send(MavioUserAPI.me())
            XCTFail("\(label) unexpectedly remained authorized.")
            throw RealBackendLifecycleError.expectedUnauthorized
        } catch let error as RealBackendLifecycleError {
            throw error
        } catch {
            try verifyTypedUnauthorized(error)
        }
    }

    private func verifyTypedUnauthorized(_ error: Error) throws {
        guard case .unauthorized(let backend, _) = error as? NetworkError else {
            throw error
        }
        guard backend?.code.isEmpty == false else {
            throw RealBackendLifecycleError.unauthorizedBackendCodeMissing
        }
    }
}

final class RealBackendSessionUITests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()

        guard ProcessInfo.processInfo.environment["MAVIO_RUN_REAL_BACKEND_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_RUN_REAL_BACKEND_TESTS=1 to run real backend UI session tests.")
        }
    }

    @MainActor
    func testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers() async throws {
        let configuration = try RealBackendConfiguration.load()
        let context = try RealBackendCoordinatedContext.make(configuration: configuration)
        defer { context.invalidateAndCancel() }
        let lease = RealBackendAccountLease(account: .make())

        do {
            lease.recordRegisteredUser(
                try await context.register(lease.account, configuration: configuration)
            )
            let state = makeSessionState(context: context)
            await state.waitForBootstrapForTesting()
            await state.waitForCurrentUserRefreshForTesting()
            XCTAssertEqual(state.displayState, .networkWiring)

            let resetGeneration = state.authenticationResetGeneration
            try await context.replaceCurrentToken(with: "ui-invalid-jwt")
            _ = await state.refreshCurrentUser(feedback: .silent)
            try await waitUntil("UI-4 login-required transition") {
                state.displayState == .loginRequired
            }
            XCTAssertEqual(
                state.toast?.text,
                "Your session has expired. Please log in again."
            )
            XCTAssertEqual(state.authenticationResetGeneration, resetGeneration + 1)

            let model = AuthenticationFlowModel(
                network: context.authenticationNetworkAdapter,
                onToast: { text, style in
                    state.presentToast(text: text, style: style)
                },
                onAuthenticated: {
                    state.authenticationFlowCompleted()
                }
            )
            model.loginEmail = lease.account.email
            model.loginPassword = lease.account.password
            model.submitLogin()
            try await waitUntil("UI-4 real re-login") {
                !model.loginIsSubmitting && state.displayState == .networkWiring
            }
            await state.waitForCurrentUserRefreshForTesting()
            XCTAssertEqual(state.snapshot?.email?.lowercased(), lease.account.email.lowercased())

            await state.logout()
            try await waitUntil("UI-5 logout transition") {
                state.displayState == .loginRequired
            }
            let logoutSnapshot = await context.userCore.currentTokenSnapshot()
            XCTAssertNil(logoutSnapshot.token)

            model.loginEmail = lease.account.email
            model.loginPassword = lease.account.password
            model.submitLogin()
            try await waitUntil("UI-5 re-login") {
                !model.loginIsSubmitting && state.displayState == .networkWiring
            }
            await state.waitForCurrentUserRefreshForTesting()

            await state.deleteAccount(confirmed: true)
            try await waitUntil("UI-6 delete-account transition") {
                state.displayState == .loginRequired
            }
            let deletionSnapshot = await context.userCore.currentTokenSnapshot()
            XCTAssertNil(deletionSnapshot.token)
            lease.markDeleted()
        } catch {
            try? await lease.cleanup(configuration: configuration)
            XCTFail("Real backend UI session lifecycle failed: \(safeDiagnosticDescription(for: error))")
            throw error
        }
    }

    @MainActor
    func testExtendedRegistrationLoginAndPasswordResetFlows() async throws {
        guard ProcessInfo.processInfo.environment["MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS"] == "1" else {
            throw XCTSkip("Set MAVIO_RUN_REAL_BACKEND_EXTENDED_TESTS=1 to run extended UI flows.")
        }

        let configuration = try RealBackendConfiguration.load()
        let context = try RealBackendCoordinatedContext.make(configuration: configuration)
        defer { context.invalidateAndCancel() }
        let lease = RealBackendAccountLease(account: .make())

        do {
            let state = makeSessionState(context: context)
            await state.waitForBootstrapForTesting()
            XCTAssertEqual(state.displayState, .loginRequired)

            let model = AuthenticationFlowModel(
                network: context.authenticationNetworkAdapter,
                onToast: { text, style in
                    state.presentToast(text: text, style: style)
                },
                onRegistrationCommitted: {
                    await state.registrationFlowCommitted()
                },
                onAuthenticated: {
                    state.authenticationFlowCompleted()
                }
            )

            model.registrationEmail = lease.account.email
            model.registrationPassword = lease.account.password
            model.requestRegistrationCode()
            try await waitUntil("UI-1 verification route") {
                !model.registrationIsRequestingCode
                    && model.registrationDestination == .verification
            }
            model.registrationCode = configuration.verificationCode
            model.submitRegistration()
            try await waitUntil("UI-1 registration success") {
                !model.registrationIsSubmitting
                    && model.registrationDestination == .success
            }
            state.authenticationFlowCompleted()
            try await waitUntil("UI-1 authenticated route") {
                state.displayState == .networkWiring
            }
            await state.waitForCurrentUserRefreshForTesting()
            guard let registeredSnapshot = state.snapshot else {
                throw RealBackendLifecycleError.cleanupIdentityMissing
            }
            guard registeredSnapshot.email?.lowercased() == lease.account.email.lowercased() else {
                throw RealBackendLifecycleError.profileEmailMismatch(
                    expected: lease.account.email,
                    actual: registeredSnapshot.email
                )
            }
            try lease.recordRegisteredUserID(registeredSnapshot.id)

            await state.logout()
            try await waitUntil("UI-2 login entry") {
                state.displayState == .loginRequired
            }
            model.loginEmail = lease.account.email
            model.loginPassword = lease.account.password
            model.submitLogin()
            try await waitUntil("UI-2 authenticated route") {
                !model.loginIsSubmitting && state.displayState == .networkWiring
            }

            await state.logout()
            try await waitUntil("UI-3 forgot-password entry") {
                state.displayState == .loginRequired
            }
            model.forgotPasswordEmail = lease.account.email
            model.requestPasswordResetCode()
            try await waitUntil("UI-3 reset-code route") {
                !model.resetIsRequestingCode && model.resetDestinationIsPresented
            }
            model.resetCode = configuration.verificationCode
            model.verifyPasswordResetCode()
            try await waitUntil("UI-3 reset-code check") {
                !model.resetIsCheckingCode && model.resetDestination == .password
            }
            model.resetNewPassword = lease.account.replacementPassword
            model.resetPasswordConfirmation = lease.account.replacementPassword
            model.submitPasswordReset()
            try await waitUntil("UI-3 password reset") {
                !model.resetIsSubmitting
                    && !model.resetDestinationIsPresented
                    && model.path == [.login]
            }
            lease.recordPasswordChange(lease.account.replacementPasswordHash)
            model.loginEmail = lease.account.email
            model.loginPassword = lease.account.replacementPassword
            model.submitLogin()
            try await waitUntil("UI-3 recovered login") {
                !model.loginIsSubmitting && state.displayState == .networkWiring
            }
            await state.waitForCurrentUserRefreshForTesting()
            XCTAssertEqual(state.snapshot?.email?.lowercased(), lease.account.email.lowercased())
            try await lease.cleanup(configuration: configuration)
        } catch {
            try? await lease.cleanup(configuration: configuration)
            XCTFail("Extended real backend UI flows failed: \(safeDiagnosticDescription(for: error))")
            throw error
        }
    }

    @MainActor
    private func makeSessionState(
        context: RealBackendCoordinatedContext
    ) -> AppSessionViewState {
        let noticeCoordinator = CreditsNoticeCoordinator(
            fetchNotice: { nil },
            markRead: { _ in },
            refreshCurrentUser: {}
        )
        return AppSessionViewState(
            userCore: context.userCore,
            loadCurrentUser: {
                try await context.client.send(MavioUserAPI.me())
            },
            creditsNoticeCoordinator: noticeCoordinator,
            retireSessionForLogout: {
                try await MavioAPIClient.retireSessionForSignOut(
                    using: context.coordinator,
                    userCore: context.userCore
                )
            },
            sendRetiredSessionSignOut: { authorization in
                try await MavioAPIClient.sendRetiredSessionSignOut(
                    authorization,
                    using: context.client
                )
            },
            deleteAccountRequest: {
                _ = try await context.client.send(MavioUserAPI.deleteAccount())
            },
            accountCleanupTarget: { userID in
                AnalysisSessionStore.accountCleanupTarget(ownerUserID: userID)
            },
            appendAccountCleanup: { _ in },
            purgeAccountData: { _ in },
            removeAccountCleanup: { _ in }
        )
    }

    @MainActor
    private func waitUntil(
        _ label: String,
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Timed out waiting for \(label).")
        throw RealBackendLifecycleError.uiTransitionTimedOut
    }
}

final class RealBackendConfigurationTests: XCTestCase {
    func testLoadAcceptsRealBackendBaseURLAlias() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_REAL_BACKEND_BASE_URL": "https://real.example.test",
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://real.example.test")
    }

    func testLoadPrefersTestBaseURLOverRealBackendAlias() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_BASE_URL": "https://test.example.test",
            "MAVIO_REAL_BACKEND_BASE_URL": "https://real.example.test",
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://test.example.test")
    }

    func testLoadRequiresExplicitVerificationCodeByDefault() {
        XCTAssertThrowsError(try RealBackendConfiguration.load(environment: [:])) { error in
            guard case RealBackendLifecycleError.missingVerificationCode = error else {
                return XCTFail("Expected missingVerificationCode, got \(error)")
            }
        }
    }

    func testLoadRequiresExplicitBaseURLInReleaseGateMode() {
        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_RELEASE_GATE": "1",
                "MAVIO_TEST_VERIFICATION_CODE": "123456"
            ])
        ) { error in
            guard case RealBackendLifecycleError.missingReleaseGateBaseURL = error else {
                return XCTFail("Expected missingReleaseGateBaseURL, got \(error)")
            }
        }
    }

    func testLoadAllowsDefaultBaseURLOutsideReleaseGateMode() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "https://testing.api.volosophy.ai")
    }

    func testLoadRejectsCleartextBaseURLWithoutExplicitOptIn() {
        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_BASE_URL": "HTTP://testing.api.mavio.ai:9000",
                "MAVIO_TEST_VERIFICATION_CODE": "123456"
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1."
            )
        }
    }

    func testLoadAllowsCleartextBaseURLWithExplicitOptIn() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_BASE_URL": "http://localhost:9000",
            "MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND": "1",
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.baseURL.absoluteString, "http://localhost:9000")
    }

    func testLoadReleaseGateRejectsDefaultVerificationCodeFallback() {
        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_RELEASE_GATE": "1",
                "MAVIO_TEST_BASE_URL": "https://release-gate.example.test",
                "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
            ])
        ) { error in
            guard case RealBackendLifecycleError.missingReleaseGateVerificationCode = error else {
                return XCTFail("Expected missingReleaseGateVerificationCode, got \(error)")
            }
            XCTAssertEqual(String(describing: error), "MAVIO_RELEASE_GATE=1 requires an explicit verification code.")
        }
    }

    func testLoadAcceptsVerificationCodeFromTestEnvironmentFirst() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE": "123456",
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "654321"
        ])

        XCTAssertEqual(configuration.verificationCode, "123456")
    }

    func testLoadAcceptsVerificationCodeFromFileBeforeEnvironmentSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\n")

        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path,
            "MAVIO_TEST_VERIFICATION_CODE": "123456"
        ])

        XCTAssertEqual(configuration.verificationCode, "246810")
    }

    func testLoadRejectsMultilineVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\n135790\n")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
        }
    }

    func testLoadRejectsEmbeddedNewlineVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\n135790")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
            XCTAssertFalse(String(describing: error).contains("135790"))
        }
    }

    func testLoadRejectsLeadingNewlineVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let fileURL = try makeVerificationCodeFile(contents: "\n246810")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
        }
    }

    func testLoadRejectsCarriageReturnVerificationCodeFile() throws {
        let fileURL = try makeVerificationCodeFile(contents: "246810\r\n")

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=multiLine pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains("246810"))
        }
    }

    func testLoadRejectsOversizedVerificationCodeFileWithoutLeakingPathOrSecret() throws {
        let secret = String(repeating: "1", count: 65)
        let fileURL = try makeVerificationCodeFile(contents: secret)

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": fileURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=tooLarge pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(fileURL.path))
            XCTAssertFalse(String(describing: error).contains(secret))
        }
    }

    func testLoadRejectsDirectoryVerificationCodeFileWithoutLeakingPath() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-real-backend-code-dir-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directoryURL)
        }

        XCTAssertThrowsError(
            try RealBackendConfiguration.load(environment: [
                "MAVIO_TEST_VERIFICATION_CODE_FILE": directoryURL.path
            ])
        ) { error in
            XCTAssertEqual(
                String(describing: error),
                "Invalid verification code file. reason=notRegular pathPresent=true"
            )
            XCTAssertFalse(String(describing: error).contains(directoryURL.path))
        }
    }

    func testLoadAcceptsRealBackendVerificationCode() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_REAL_BACKEND_VERIFICATION_CODE": "654321"
        ])

        XCTAssertEqual(configuration.verificationCode, "654321")
    }

    func testLoadOnlyUsesDefaultVerificationCodeWhenOptedIn() throws {
        let configuration = try RealBackendConfiguration.load(environment: [
            "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
        ])

        XCTAssertEqual(configuration.verificationCode, "037941")
    }

    private func makeVerificationCodeFile(contents: String) throws -> URL {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mavio-real-backend-code-\(UUID().uuidString)")
        try contents.write(to: fileURL, atomically: true, encoding: .utf8)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: fileURL)
        }
        return fileURL
    }
}

private struct RealBackendConfiguration: Sendable {
    private static let maxVerificationCodeFileBytes: UInt64 = 64

    let baseURL: URL
    let verificationCode: String

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> Self {
        let baseURLString = try baseURLString(environment: environment)
        guard let baseURL = URL(string: baseURLString) else {
            XCTFail("Invalid real backend base URL. baseURLPresent=true")
            throw NetworkError.invalidURL
        }
        try validateCleartextOptIn(baseURL: baseURL, environment: environment)

        return RealBackendConfiguration(
            baseURL: baseURL,
            verificationCode: try verificationCode(environment: environment)
        )
    }

    private static func baseURLString(environment: [String: String]) throws -> String {
        if let baseURL = nonEmpty(environment["MAVIO_TEST_BASE_URL"]) {
            return baseURL
        }
        if let baseURL = nonEmpty(environment["MAVIO_REAL_BACKEND_BASE_URL"]) {
            return baseURL
        }
        if environment["MAVIO_RELEASE_GATE"] == "1" {
            throw RealBackendLifecycleError.missingReleaseGateBaseURL
        }
        return "https://testing.api.volosophy.ai"
    }

    private static func validateCleartextOptIn(baseURL: URL, environment: [String: String]) throws {
        guard baseURL.scheme?.lowercased() == "http" else {
            return
        }
        guard environment["MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND"] == "1" else {
            throw RealBackendLifecycleError.cleartextBaseURLRequiresOptIn
        }
    }

    private static func verificationCode(environment: [String: String]) throws -> String {
        if let path = environment["MAVIO_TEST_VERIFICATION_CODE_FILE"], !path.isEmpty {
            return try readVerificationCodeFile(path)
        }

        if let path = environment["MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE"], !path.isEmpty {
            return try readVerificationCodeFile(path)
        }

        if let code = environment["MAVIO_TEST_VERIFICATION_CODE"], !code.isEmpty {
            return code
        }

        if let code = environment["MAVIO_REAL_BACKEND_VERIFICATION_CODE"], !code.isEmpty {
            return code
        }

        if environment["MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE"] == "1" {
            if environment["MAVIO_RELEASE_GATE"] == "1" {
                throw RealBackendLifecycleError.missingReleaseGateVerificationCode
            }
            return "037941"
        }

        throw RealBackendLifecycleError.missingVerificationCode
    }

    private static func readVerificationCodeFile(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: path)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "notRegular")
        }
        let fileHandle = try FileHandle(forReadingFrom: url)
        defer {
            try? fileHandle.close()
        }
        let data = try fileHandle.read(upToCount: Int(maxVerificationCodeFileBytes) + 1) ?? Data()
        guard data.count <= Int(maxVerificationCodeFileBytes) else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "tooLarge")
        }
        guard let contents = String(data: data, encoding: .utf8) else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "invalidEncoding")
        }
        guard !contents.contains("\r") else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "multiLine")
        }
        let normalized = contents.hasSuffix("\n") ? String(contents.dropLast()) : contents
        guard normalized.rangeOfCharacter(from: .newlines) == nil else {
            throw RealBackendLifecycleError.invalidVerificationCodeFile(reason: "multiLine")
        }
        let value = normalized.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else {
            throw RealBackendLifecycleError.missingVerificationCode
        }
        return value
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return nil
        }
        return value
    }
}

private struct DisposableRealBackendAccount: Sendable {
    let email: String
    let password: String
    let passwordHash: String

    var replacementPasswordHash: String {
        Self.sha256Hex(replacementPassword)
    }

    var replacementPassword: String {
        "replacement-\(passwordHash)"
    }

    static func make(now: Date = Date(), uuid: UUID = UUID()) -> DisposableRealBackendAccount {
        let timestamp = Int(now.timeIntervalSince1970)
        let uuidPrefix = String(uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8))
        let password = "mavio-ios-real-backend-tests-\(timestamp)-\(uuidPrefix)"

        return DisposableRealBackendAccount(
            email: "mavio-ios-realbackend+\(timestamp)-\(uuidPrefix)@example.com",
            password: password,
            passwordHash: sha256Hex(password)
        )
    }

    private static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

private final class RealBackendAccountLease {
    let account: DisposableRealBackendAccount
    private(set) var email: String
    private(set) var passwordHash: String
    private(set) var userID: String?
    private var previousPasswordHashes: [String] = []
    private var deleted = false

    init(account: DisposableRealBackendAccount) {
        self.account = account
        self.email = account.email
        self.passwordHash = account.passwordHash
    }

    func recordPasswordChange(_ passwordHash: String) {
        previousPasswordHashes.insert(self.passwordHash, at: 0)
        self.passwordHash = passwordHash
    }

    func recordRegisteredUser(_ profile: UserView) {
        userID = profile.id
    }

    func recordRegisteredUserID(_ userID: String) throws {
        guard !userID.isEmpty else {
            throw RealBackendLifecycleError.profileUserIDMismatch
        }
        self.userID = userID
    }

    func markDeleted() {
        deleted = true
    }

    func cleanup(configuration: RealBackendConfiguration) async throws {
        guard !deleted else { return }
        guard let userID, !userID.isEmpty else {
            throw RealBackendLifecycleError.cleanupIdentityMissing
        }
        let context = try RealBackendLifecycleContext.make(configuration: configuration)
        defer { context.invalidateAndCancel() }
        var lastError: Error?

        for candidate in [passwordHash] + Array(previousPasswordHashes.prefix(1)) {
            do {
                let jwt = try await context.client.send(
                    MavioAuthAPI.signIn(.emailPassword(email: email, passwordHash: candidate))
                )
                await context.authSession.update(token: jwt.token)
                let profile = try await context.client.send(MavioUserAPI.me())
                try verifyDisposableAccountIdentity(
                    profile,
                    email: account.email,
                    userID: userID
                )
                try await deleteVerifiedDisposableAccount(
                    with: context.client,
                    email: account.email,
                    userID: userID
                )
                deleted = true
                return
            } catch {
                lastError = error
            }
        }

        throw lastError ?? RealBackendLifecycleError.cleanupFailed
    }
}

private final class RealBackendEventRecorder: NetworkLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var events: [NetworkObservationEvent] = []

    func log(_ event: NetworkObservationEvent) {
        lock.withLock {
            events.append(event)
        }
    }

    func reset() {
        lock.withLock {
            events.removeAll(keepingCapacity: true)
        }
    }

    var refreshRequestCount: Int {
        lock.withLock {
            events.filter {
                $0.kind == .request
                    && $0.request.method == "POST"
                    && $0.request.url.pathSegmentCount == 3
            }.count
        }
    }
}

private struct RealBackendCoordinatedContext: Sendable {
    let userCore: UserCore
    let coordinator: AppAuthSessionCoordinator
    let client: MavioNetwork.NetworkClient

    var authenticationNetworkAdapter: AuthenticationNetworkAdapter {
        AuthenticationNetworkAdapter(
            beginAuthSessionCommit: {
                try await MavioAPIClient.beginAuthSessionCommitAdmission(using: coordinator)
            },
            signIn: { payload in
                try await client.send(MavioAuthAPI.signIn(payload))
            },
            requestCode: { email, purpose in
                _ = try await client.send(MavioVerificationAPI.requestCode(email: email, purpose: purpose))
            },
            checkResetCode: { email, code in
                _ = try await client.send(MavioUserAPI.checkResetCode(email: email, code: code))
            },
            resetPassword: { email, code, passwordHash in
                _ = try await client.send(
                    MavioUserAPI.resetPassword(
                        email: email,
                        code: code,
                        newPasswordHash: passwordHash
                    )
                )
            },
            commitAuthSession: { jwt, generation in
                await MavioAPIClient.commitAuthSession(
                    jwt,
                    expectedSessionGeneration: generation,
                    using: coordinator
                )
            },
            isAuthSessionGenerationCurrent: { generation in
                await userCore.sessionGeneration() == generation
            },
            revokeUncommittedSession: { jwt in
                try? await MavioAPIClient.sendUncommittedSessionRevoke(jwt: jwt, using: client)
            }
        )
    }

    static func make(
        configuration: RealBackendConfiguration,
        logger: any NetworkLogging = NoopNetworkLogger()
    ) throws -> Self {
        let environment = try NetworkEnvironment(baseURL: configuration.baseURL, isDebug: true)
        let userCore = UserCore()
        let managedSession = MavioAPIClient.createCustomSession(
            configuration: SessionConfiguration(
                timeoutIntervalForRequest: 30.0,
                timeoutIntervalForResource: 60.0,
                requestCachePolicy: .reloadIgnoringLocalCacheData,
                urlCache: nil,
                networkServiceType: .default,
                cookiePolicy: .disabled,
                bypassSystemProxy: true
            )
        )
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: RealBackendEnvironmentProvider(environment: environment),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "mavio-ios-real-backend-tests",
                appVersion: "1.0",
                appPlatform: "iOS",
                appPlatformVersion: "RealBackendTests"
            ),
            userCore: userCore,
            logger: logger,
            managedSession: managedSession
        )
        guard let coordinator = dependencies.authSession as? AppAuthSessionCoordinator else {
            throw RealBackendLifecycleError.coordinatorMissing
        }

        return RealBackendCoordinatedContext(
            userCore: userCore,
            coordinator: coordinator,
            client: MavioAPIClient.makeClient(dependencies: dependencies)
        )
    }

    func register(
        _ account: DisposableRealBackendAccount,
        configuration: RealBackendConfiguration
    ) async throws -> UserView {
        _ = try await client.send(
            MavioVerificationAPI.requestCode(email: account.email, purpose: .register)
        )
        let generation = try await MavioAPIClient.beginAuthSessionCommitAdmission(using: coordinator)
        let jwt = try await client.send(
            MavioAuthAPI.signIn(.emailRegister(
                email: account.email,
                passwordHash: account.passwordHash,
                code: configuration.verificationCode
            ))
        )
        try validateBearerToken(jwt)
        guard await MavioAPIClient.commitAuthSession(
            jwt,
            expectedSessionGeneration: generation,
            using: coordinator
        ) else {
            try? await MavioAPIClient.sendUncommittedSessionRevoke(jwt: jwt, using: client)
            throw RealBackendLifecycleError.loginCommitRejected
        }
        return try await client.send(MavioUserAPI.me())
    }

    func signIn(email: String, passwordHash: String) async throws {
        let generation = try await MavioAPIClient.beginAuthSessionCommitAdmission(using: coordinator)
        let jwt = try await client.send(
            MavioAuthAPI.signIn(.emailPassword(email: email, passwordHash: passwordHash))
        )
        try validateBearerToken(jwt)
        guard await MavioAPIClient.commitAuthSession(
            jwt,
            expectedSessionGeneration: generation,
            using: coordinator
        ) else {
            try? await MavioAPIClient.sendUncommittedSessionRevoke(jwt: jwt, using: client)
            throw RealBackendLifecycleError.loginCommitRejected
        }
    }

    func currentToken() async throws -> String {
        guard let token = (await userCore.currentToken())?.token, !token.isEmpty else {
            throw RealBackendLifecycleError.emptyToken
        }
        return token
    }

    func setLocalExpiry(_ expiresAt: Date) async throws {
        let snapshot = await userCore.currentTokenSnapshot()
        guard let current = snapshot.token,
              try await userCore.updateTokenIfSessionGenerationReturningCurrentGeneration(
                  token: Token(token: current.token, expiresAt: expiresAt),
                  expectedGeneration: snapshot.sessionGeneration
              ) != nil else {
            throw RealBackendLifecycleError.localTokenUpdateRejected
        }
    }

    func replaceCurrentToken(with token: String) async throws {
        let snapshot = await userCore.currentTokenSnapshot()
        guard try await userCore.updateTokenIfSessionGenerationReturningCurrentGeneration(
            token: Token(token: token, expiresAt: Date().addingTimeInterval(3_600)),
            expectedGeneration: snapshot.sessionGeneration
        ) != nil else {
            throw RealBackendLifecycleError.localTokenUpdateRejected
        }
    }

    func invalidateAndCancel() {
        client.sessionOwner?.invalidateAndCancel()
    }
}

private struct RealBackendLifecycleContext: Sendable {
    let authSession: RealBackendAuthSession
    let client: MavioNetwork.NetworkClient

    static func make(configuration: RealBackendConfiguration) throws -> Self {
        let environment = try NetworkEnvironment(baseURL: configuration.baseURL, isDebug: true)
        let authSession = RealBackendAuthSession()
        let managedSession = MavioAPIClient.createCustomSession(
            configuration: SessionConfiguration(
                timeoutIntervalForRequest: 30.0,
                timeoutIntervalForResource: 60.0,
                requestCachePolicy: .reloadIgnoringLocalCacheData,
                urlCache: nil,
                networkServiceType: .default,
                cookiePolicy: .disabled,
                bypassSystemProxy: true
            )
        )
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: RealBackendEnvironmentProvider(environment: environment),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "mavio-ios-real-backend-tests",
                appVersion: "1.0",
                appPlatform: "iOS",
                appPlatformVersion: "RealBackendTests"
            ),
            authSession: authSession,
            logger: NoopNetworkLogger(),
            managedSession: managedSession
        )

        return RealBackendLifecycleContext(
            authSession: authSession,
            client: MavioAPIClient.makeClient(dependencies: dependencies)
        )
    }

    func invalidateAndCancel() {
        client.sessionOwner?.invalidateAndCancel()
    }
}

private struct RealBackendEnvironmentProvider: NetworkEnvironmentProviding {
    let environment: NetworkEnvironment
}

private actor RealBackendAuthSession: AuthSessionRefreshing, AuthSessionCurrentAccessTokenProviding {
    private var token: String?

    func update(token: String) {
        self.token = token
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await currentAccessTokenContext().token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        guard let token, !token.isEmpty else {
            throw NetworkError.invalidRequest(reason: "Real backend test access token is missing.")
        }

        return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
    }

    func handleRefreshFailure() async {}
}

private actor RealBackendCleanupRecoveryProbe {
    enum Failure: Error {
        case firstProfileFetch
    }

    struct Delete: Equatable {
        let email: String
        let userID: String
    }

    struct Snapshot {
        let restoredTokens: [String]
        let profileFetchCount: Int
        let deletes: [Delete]
    }

    private let profile: UserView
    private var restoredTokens: [String] = []
    private var profileFetchCount = 0
    private var deletes: [Delete] = []

    init(profile: UserView) {
        self.profile = profile
    }

    func firstProfileFetch() throws -> UserView {
        profileFetchCount += 1
        throw Failure.firstProfileFetch
    }

    func restore(token: String) {
        restoredTokens.append(token)
    }

    func cleanupProfileFetch() -> UserView {
        profileFetchCount += 1
        return profile
    }

    func delete(email: String, userID: String) {
        deletes.append(Delete(email: email, userID: userID))
    }

    func snapshot() -> Snapshot {
        Snapshot(
            restoredTokens: restoredTokens,
            profileFetchCount: profileFetchCount,
            deletes: deletes
        )
    }
}

private enum RealBackendLifecycleError: Error, CustomStringConvertible {
    case missingVerificationCode
    case missingReleaseGateBaseURL
    case missingReleaseGateVerificationCode
    case cleartextBaseURLRequiresOptIn
    case invalidVerificationCodeFile(reason: String)
    case emptyToken
    case unexpectedTokenType(String)
    case expiredToken(expiresAtUnixSeconds: Int64)
    case profileEmailMismatch(expected: String, actual: String?)
    case profileUserIDMismatch
    case profileInviteCodeMissing
    case currentSessionMissing
    case otherSessionMissing
    case coordinatorMissing
    case loginCommitRejected
    case localTokenUpdateRejected
    case expectedUnauthorized
    case cleanupIdentityMissing
    case cleanupFailed
    case uiTransitionTimedOut
    case unauthorizedBackendCodeMissing

    var description: String {
        switch self {
        case .missingVerificationCode:
            return "Missing real backend verification code. Set MAVIO_TEST_VERIFICATION_CODE or MAVIO_REAL_BACKEND_VERIFICATION_CODE, or set MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1 for local manual fallback."
        case .missingReleaseGateBaseURL:
            return "MAVIO_RELEASE_GATE=1 requires MAVIO_TEST_BASE_URL or MAVIO_REAL_BACKEND_BASE_URL."
        case .missingReleaseGateVerificationCode:
            return "MAVIO_RELEASE_GATE=1 requires an explicit verification code."
        case .cleartextBaseURLRequiresOptIn:
            return "Cleartext real backend base URL requires MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1."
        case .invalidVerificationCodeFile(let reason):
            return "Invalid verification code file. reason=\(reason) pathPresent=true"
        case .emptyToken:
            return "JWT token was empty."
        case .unexpectedTokenType(let tokenType):
            return "JWT token_type was '\(tokenType)', expected bearer."
        case .expiredToken(let expiresAtUnixSeconds):
            return "JWT expires_at \(expiresAtUnixSeconds) is not in the future."
        case .profileEmailMismatch(_, let actual):
            return "Profile email mismatch. expectedPresent=true actualPresent=\(actual != nil)"
        case .profileUserIDMismatch:
            return "Profile user id did not match the captured registration identity."
        case .profileInviteCodeMissing:
            return "Profile invite_code was empty."
        case .currentSessionMissing:
            return "Session list did not include a current session."
        case .otherSessionMissing:
            return "Session list did not include another session to revoke."
        case .coordinatorMissing:
            return "Real backend dependencies did not create AppAuthSessionCoordinator."
        case .loginCommitRejected:
            return "Real backend login commit was rejected as stale."
        case .localTokenUpdateRejected:
            return "Controlled local token update was rejected as stale."
        case .expectedUnauthorized:
            return "Expected the real backend request to be unauthorized."
        case .cleanupIdentityMissing:
            return "Cleanup refused because no registration user id was captured."
        case .cleanupFailed:
            return "Disposable real backend account cleanup failed."
        case .uiTransitionTimedOut:
            return "Real backend UI session transition timed out."
        case .unauthorizedBackendCodeMissing:
            return "401 response did not preserve a non-empty backend error code."
        }
    }
}

private func validateBearerToken(_ jwt: JwtDetail) throws {
    guard !jwt.token.isEmpty else {
        throw RealBackendLifecycleError.emptyToken
    }
    guard jwt.tokenType.lowercased() == "bearer" else {
        throw RealBackendLifecycleError.unexpectedTokenType(jwt.tokenType)
    }
    guard jwt.expiresAtUnixSeconds > Int64(Date().timeIntervalSince1970) else {
        throw RealBackendLifecycleError.expiredToken(expiresAtUnixSeconds: jwt.expiresAtUnixSeconds)
    }
}

private func verifyDisposableAccountIdentity(
    _ profile: UserView,
    email: String,
    userID: String
) throws {
    try verifyDisposableAccountEmail(profile, email: email)
    guard !userID.isEmpty, profile.id == userID else {
        throw RealBackendLifecycleError.profileUserIDMismatch
    }
    guard !profile.inviteCode.isEmpty else {
        throw RealBackendLifecycleError.profileInviteCodeMissing
    }
}

private func verifyDisposableAccountEmail(_ profile: UserView, email: String) throws {
    guard profile.email?.lowercased() == email.lowercased() else {
        throw RealBackendLifecycleError.profileEmailMismatch(
            expected: email,
            actual: profile.email
        )
    }
}

private func assertConcurrentProtectedReadsSucceed(
    with client: MavioNetwork.NetworkClient,
    email: String,
    userID: String
) async throws {
    async let profile = client.send(MavioUserAPI.me())
    async let sessions = client.send(MavioAuthAPI.listSessions())
    async let credits = client.send(MavioUserAPI.listCredits())

    let loadedProfile = try await profile
    let loadedSessions = try await sessions
    _ = try await credits

    try verifyDisposableAccountIdentity(loadedProfile, email: email, userID: userID)
    guard loadedSessions.contains(where: \.current) else {
        throw RealBackendLifecycleError.currentSessionMissing
    }
}

private func deleteVerifiedDisposableAccount(
    with client: MavioNetwork.NetworkClient,
    email: String,
    userID: String
) async throws {
    let profile = try await client.send(MavioUserAPI.me())
    try verifyDisposableAccountIdentity(profile, email: email, userID: userID)
    _ = try await client.send(MavioUserAPI.deleteAccount())
}

private func restoreVerifiedDisposableAccountForCleanup(
    cleanupToken: String,
    email: String,
    restoreToken: (String) async -> Void,
    loadCurrentUser: () async throws -> UserView,
    deleteVerifiedAccount: (String, String) async throws -> Void
) async throws {
    await restoreToken(cleanupToken)
    let profile = try await loadCurrentUser()
    try verifyDisposableAccountIdentity(profile, email: email, userID: profile.id)
    try await deleteVerifiedAccount(email, profile.id)
}

private func diagnosticMessage(
    _ message: String,
    configuration: RealBackendConfiguration,
    account: DisposableRealBackendAccount
) -> String {
    [
        message,
        "baseURLPresent=true",
        "accountEmailPresent=\(!account.email.isEmpty)"
    ].joined(separator: " ")
}

private func safeDiagnosticDescription(for error: Error) -> String {
    if let networkError = error as? NetworkError {
        return networkError.diagnosticSummary
    }

    return String(describing: type(of: error))
}

private func isUnauthorized(_ error: Error) -> Bool {
    if case .unauthorized = error as? NetworkError {
        return true
    }
    return false
}
