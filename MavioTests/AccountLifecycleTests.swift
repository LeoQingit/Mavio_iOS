import XCTest
import Security
@_spi(SessionEpochFencing) import MavioNetwork
@testable import Mavio

final class AccountLifecycleTests: XCTestCase {
    func testCredentialRetirementTombstoneIsDeviceOnlyAndNeverAccessGroupShared() throws {
        let capture = KeychainQueryCapture()
        let suppression = KeychainAccountCredentialRestoreSuppression(
            copyMatching: { _, _ in errSecItemNotFound },
            updateItem: { _, _ in errSecItemNotFound },
            addItem: { query, _ in
                capture.record(query as NSDictionary)
                return errSecSuccess
            },
            deleteItem: { _ in errSecSuccess }
        )

        try suppression.suppressRestore()

        let query = try XCTUnwrap(capture.query)
        XCTAssertEqual(
            query[kSecAttrAccessible as String] as? String,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String
        )
        XCTAssertEqual(query[kSecAttrSynchronizable as String] as? Bool, false)
        XCTAssertNil(query[kSecAttrAccessGroup as String])
        XCTAssertEqual(query[kSecValueData as String] as? Data, Data([1]))
    }

    @MainActor
    func testLogoutRetiresLocallyStopsAccountStateAndReturnsBeforeRemoteCompletion() async throws {
        let store = InMemoryAccountCredentialStore(token: Token(token: "account-a-token"))
        let userCore = UserCore(credentialStore: store)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let transport = LogoutTransportProbe(outcome: .offline)
        let notice = CreditNoticeView(id: "logout-notice", detail: "Credits arrived")
        let noticeFetch = NoticeFetchProbe(notice: notice)
        let notices = CreditsNoticeCoordinator(
            fetchNotice: { await noticeFetch.fetch() },
            markRead: { _ in },
            refreshCurrentUser: {},
            sleepUntil: { _ in try await Task.sleep(for: .seconds(30)) }
        )
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            creditsNoticeCoordinator: notices,
            retireSessionForLogout: {
                try await coordinator.retireSessionForSignOut()
            },
            sendRetiredSessionSignOut: { authorization in
                try await transport.send(authorization)
            }
        )
        notices.setSceneActivity(.active)
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        await noticeFetch.waitForInvocationCount(1)
        await notices.waitForFetchForTesting()
        XCTAssertEqual(state.snapshot?.id, "account-a")
        XCTAssertEqual(notices.banner, notice)
        let resetGeneration = state.authenticationResetGeneration
        let lifecycleGeneration = await userCore.accountLifecycleGeneration()
        let retained = try RetainedAccountFiles()
        defer { retained.remove() }
        let teardown = BlockingLocalExitPreparation()

        let logout = Task { @MainActor in
            await MainTabLogoutAction.perform(
                sessionState: state,
                completeAccountExit: { await teardown.prepare() }
            )
        }
        await teardown.waitUntilStarted()

        await transport.waitUntilStarted()
        let remoteBeforeTeardown = await transport.invocationCount
        let tokenAfterRetirement = await userCore.currentToken()
        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.snapshot)
        XCTAssertNil(state.currentIdentity)
        XCTAssertEqual(state.currentUser, .placeholder)
        XCTAssertNil(notices.banner)
        XCTAssertEqual(state.authenticationResetGeneration, resetGeneration + 1)
        XCTAssertFalse(state.isLoggingOut)
        XCTAssertNil(tokenAfterRetirement)
        XCTAssertEqual(remoteBeforeTeardown, 1)

        await teardown.finish()
        await logout.value

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.snapshot)
        XCTAssertNil(state.currentIdentity)
        XCTAssertEqual(state.currentUser, .placeholder)
        XCTAssertNil(state.toast)
        XCTAssertEqual(state.authenticationResetGeneration, resetGeneration + 1)
        let retiredLifecycleGeneration = await userCore.accountLifecycleGeneration()
        XCTAssertGreaterThan(retiredLifecycleGeneration, lifecycleGeneration)
        let teardownCount = await teardown.invocationCount
        let retiredToken = await userCore.currentToken()
        let transportCompletedBeforeRelease = await transport.didComplete
        XCTAssertEqual(teardownCount, 1)
        XCTAssertNil(retiredToken)
        XCTAssertNil(try store.load())
        XCTAssertTrue(retained.allExist)
        XCTAssertFalse(transportCompletedBeforeRelease)

        notices.setSceneActivity(.active)
        await transport.finish()
        await transport.waitUntilCompleted()
        for _ in 0..<30 { await Task.yield() }

        XCTAssertNil(state.toast)
        let transportCount = await transport.invocationCount
        let noticeCount = await noticeFetch.invocationCount
        XCTAssertEqual(transportCount, 1)
        XCTAssertEqual(noticeCount, 1)
    }

    @MainActor
    func testRetirementFailureKeepsAuthenticatedAccountIntactAndSkipsTeardownAndRemote() async throws {
        let token = Token(token: "durable-account-token")
        let store = InMemoryAccountCredentialStore(token: token)
        let userCore = UserCore(credentialStore: store)
        let transport = LogoutTransportProbe(outcome: .success)
        let notice = CreditNoticeView(id: "notice", detail: "Credits arrived")
        let noticeFetch = NoticeFetchProbe(notice: notice)
        let notices = CreditsNoticeCoordinator(
            fetchNotice: { await noticeFetch.fetch() },
            markRead: { _ in },
            refreshCurrentUser: {},
            sleepUntil: { _ in try await Task.sleep(for: .seconds(30)) }
        )
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account") },
            creditsNoticeCoordinator: notices,
            retireSessionForLogout: { throw AccountLifecycleFailure.retirement },
            sendRetiredSessionSignOut: { authorization in
                try await transport.send(authorization)
            }
        )
        notices.setSceneActivity(.active)
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        await noticeFetch.waitForInvocationCount(1)
        await notices.waitForFetchForTesting()
        let snapshot = try XCTUnwrap(state.snapshot)
        let identity = try XCTUnwrap(state.currentIdentity)
        let resetGeneration = state.authenticationResetGeneration
        let teardown = LocalExitPreparationProbe()

        await MainTabLogoutAction.perform(
            sessionState: state,
            completeAccountExit: { await teardown.prepare() }
        )

        let teardownCount = await teardown.invocationCount
        let remoteCount = await transport.invocationCount
        let admitted = await state.admitAccountAction { true }
        let currentToken = await userCore.currentToken()
        XCTAssertEqual(teardownCount, 0)
        XCTAssertEqual(remoteCount, 0)
        XCTAssertEqual(state.displayState, .networkWiring)
        XCTAssertEqual(state.snapshot, snapshot)
        XCTAssertEqual(state.currentIdentity, identity)
        XCTAssertEqual(state.creditsNoticeCoordinator.banner, notice)
        XCTAssertEqual(state.authenticationResetGeneration, resetGeneration)
        XCTAssertNil(state.toast)
        XCTAssertEqual(admitted, identity)
        XCTAssertEqual(currentToken, token)
        XCTAssertEqual(try store.load(), token)
    }

    @MainActor
    func testRepeatedLogoutAdmitsOnceAndOldRemoteCompletionCannotAffectNewLogin() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-a-token"))
        )
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let transport = LogoutTransportProbe(outcome: .success)
        let retirement = LogoutRetirementProbe(coordinator: coordinator)
        let preparation = LocalExitPreparationProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            retireSessionForLogout: { try await retirement.retire() },
            sendRetiredSessionSignOut: { authorization in
                try await transport.send(authorization)
            }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        async let first: Void = state.logout { await preparation.prepare() }
        async let duplicate: Void = state.logout { await preparation.prepare() }
        _ = await (first, duplicate)
        await transport.waitUntilStarted()

        let retirementCount = await retirement.invocationCount
        let preparationCount = await preparation.invocationCount
        let transportCount = await transport.invocationCount
        XCTAssertEqual(retirementCount, 1)
        XCTAssertEqual(preparationCount, 1)
        XCTAssertEqual(transportCount, 1)

        let generationB = try await coordinator.beginAuthSessionCommit()
        let committedB = await coordinator.commitAuthSession(
            JwtDetail(
                token: "account-b-token",
                tokenType: "Bearer",
                expiresAtUnixSeconds: 4_102_444_800
            ),
            expectedSessionGeneration: generationB
        )
        XCTAssertTrue(committedB)

        await transport.finish()
        await transport.waitUntilCompleted()

        let currentToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(currentToken, "account-b-token")
        XCTAssertFalse(loginRequired)
        XCTAssertNil(state.toast)
    }

    @MainActor
    func testNewLoginCommittedAfterRetirementBeforeLogoutApplicationKeepsNewAccountUI() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-a-token"))
        )
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let users = AccountUserSequence(ids: ["account-a", "account-b"])
        let retirementApplication = BlockingRetirementApplication()
        let transport = LogoutTransportProbe(outcome: .success)
        let teardown = LocalExitPreparationProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await users.load() },
            retireSessionForLogout: {
                let result = try await coordinator.retireSessionForSignOut()
                await retirementApplication.block()
                return result
            },
            sendRetiredSessionSignOut: { authorization in
                try await transport.send(authorization)
            }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        XCTAssertEqual(state.snapshot?.id, "account-a")

        let logout = Task { @MainActor in
            await state.logout { await teardown.prepare() }
        }
        await retirementApplication.waitUntilBlocked()

        let loginGeneration = try await coordinator.beginAuthSessionCommit()
        let committed = await coordinator.commitAuthSession(
            JwtDetail(
                token: "account-b-token",
                tokenType: "Bearer",
                expiresAtUnixSeconds: 4_102_444_800
            ),
            expectedSessionGeneration: loginGeneration
        )
        XCTAssertTrue(committed)
        state.authenticationFlowCompleted()
        for _ in 0..<100 where state.displayState != .networkWiring { await Task.yield() }
        await state.waitForCurrentUserRefreshForTesting()
        XCTAssertEqual(state.snapshot?.id, "account-b")

        await retirementApplication.release()
        await logout.value
        await transport.waitUntilStarted()
        for _ in 0..<20 { await Task.yield() }

        let currentToken = await userCore.currentToken()?.token
        let remoteCount = await transport.invocationCount
        let teardownCount = await teardown.invocationCount
        XCTAssertEqual(currentToken, "account-b-token")
        XCTAssertEqual(state.displayState, .networkWiring)
        XCTAssertEqual(state.snapshot?.id, "account-b")
        XCTAssertEqual(remoteCount, 1)
        XCTAssertEqual(teardownCount, 1)

        await transport.finish()
        await transport.waitUntilCompleted()
    }

    @MainActor
    func testRemoteTimeoutOfflineNon2xxAndCancellationAreSilentAndNeverRetried() async throws {
        for outcome in LogoutTransportOutcome.failures {
            let userCore = UserCore(
                credentialStore: InMemoryAccountCredentialStore(
                    token: Token(token: "account-token")
                )
            )
            let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
                throw AccountLifecycleFailure.unexpectedRefresh
            }
            let transport = LogoutTransportProbe(outcome: outcome)
            let state = AppSessionViewState(
                userCore: userCore,
                loadCurrentUser: { Self.userView(id: "account") },
                retireSessionForLogout: { try await coordinator.retireSessionForSignOut() },
                sendRetiredSessionSignOut: { authorization in
                    try await transport.send(authorization)
                }
            )
            await state.waitForBootstrapForTesting()
            await state.waitForCurrentUserRefreshForTesting()

            await state.logout()
            await transport.waitUntilStarted()
            await transport.finish()
            await transport.waitUntilCompleted()
            for _ in 0..<50 { await Task.yield() }

            let invocationCount = await transport.invocationCount
            XCTAssertEqual(invocationCount, 1, String(describing: outcome))
            XCTAssertEqual(state.displayState, .loginRequired, String(describing: outcome))
            XCTAssertNil(state.toast, String(describing: outcome))
        }
    }

    @MainActor
    func testLogoutFreezesNewAccountIntentBeforeLocalPreparationCompletes() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        )
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let preparation = BlockingLocalExitPreparation()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account") },
            retireSessionForLogout: { try await coordinator.retireSessionForSignOut() },
            sendRetiredSessionSignOut: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        XCTAssertNotNil(state.currentIdentity)

        let logout = Task { @MainActor in
            await state.logout { await preparation.prepare() }
        }
        await preparation.waitUntilStarted()

        let admitted = await state.admitAccountAction { true }
        XCTAssertNil(admitted)

        await preparation.finish()
        await logout.value
        XCTAssertEqual(state.displayState, .loginRequired)
    }

    @MainActor
    func testRequestAdmittedBeforeLogoutCannotPublishAfterRetirement() async throws {
        let load = CurrentUserGate()
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-a-token"))
        )
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await load.load() },
            retireSessionForLogout: { try await coordinator.retireSessionForSignOut() },
            sendRetiredSessionSignOut: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await load.waitUntilStarted()

        await state.logout()
        await load.succeed(with: Self.userView(id: "stale-account-a"))
        await state.waitForCurrentUserRefreshForTesting()
        for _ in 0..<50 { await Task.yield() }

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.snapshot)
        XCTAssertNil(state.currentIdentity)
        let currentSnapshot = await userCore.currentSnapshot()
        XCTAssertNil(currentSnapshot)
    }

    func testDeletionFreezePreservesReadableAccountAndOnlyRejectsNewWrites() async throws {
        let token = Token(token: "account-token")
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: token)
        )
        _ = try await userCore.restoreCredential()
        let generationValue = await userCore.authenticatedAccountLifecycleGeneration()
        let generation = try XCTUnwrap(generationValue)
        let snapshot = CurrentUserSnapshot(Self.userView(id: "account-a"))
        let didPublish = await userCore.update(
            snapshot: snapshot,
            expectedAccountLifecycleGeneration: generation
        )
        XCTAssertTrue(didPublish)
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)

        let admission = await userCore.beginAccountDeletion()
        let duplicate = await userCore.beginAccountDeletion()
        let readableIdentity = await userCore.currentIdentity()
        let readableSnapshot = await userCore.currentSnapshot()
        let frozenWriteIdentity = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(admission, identity)
        XCTAssertNil(duplicate)
        XCTAssertEqual(readableIdentity, identity)
        XCTAssertEqual(readableSnapshot, snapshot)
        XCTAssertNil(frozenWriteIdentity)

        let tokenGeneration = await userCore.sessionGeneration()
        _ = try await userCore.updateTokenIfSessionGenerationReturningCurrentGeneration(
            token: Token(token: "refreshed-token"),
            expectedGeneration: tokenGeneration
        )
        let identityAfterRefresh = await userCore.currentIdentity()
        let writeDuringRefresh = await userCore.currentAccountWriteIdentity()
        let didCancel = await userCore.cancelAccountDeletionIfCurrent(identity)
        let writeAfterCancellation = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(identityAfterRefresh, identity)
        XCTAssertNil(writeDuringRefresh)
        XCTAssertTrue(didCancel)
        XCTAssertEqual(writeAfterCancellation, identity)
    }

    func testExpectedDeletionAdmissionRejectsDifferentCurrentIdentityWithoutFreezingAccount() async throws {
        let store = InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        let generation = await userCore.accountLifecycleGeneration()
        let didPublish = await userCore.update(
            snapshot: CurrentUserSnapshot(Self.userView(id: "account-a")),
            expectedAccountLifecycleGeneration: generation
        )
        XCTAssertTrue(didPublish)
        let identityValue = await userCore.currentIdentity()
        let currentIdentity = try XCTUnwrap(identityValue)
        let expectedIdentity = UserSessionIdentity(userID: "account-b", generation: currentIdentity.generation)

        let admission = await userCore.beginAccountDeletion(expectedIdentity: expectedIdentity)

        XCTAssertNil(admission)
        let writeIdentity = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(writeIdentity, currentIdentity)
    }

    @MainActor
    func testExpectedDeletionIdentityMismatchSkipsRequestCleanupAndPresentation() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        )
        let events = AccountDeletionEventProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: { await events.record("request") },
            appendAccountCleanup: { _ in events.recordSync("cleanup") },
            purgeAccountData: { _ in await events.record("purge") },
            removeAccountCleanup: { _ in events.recordSync("remove") }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        let capturedIdentity = try XCTUnwrap(state.currentIdentity)

        await userCore.update(user: User(id: "account-b"))
        let currentIdentityValue = await userCore.currentIdentity()
        let currentIdentity = try XCTUnwrap(currentIdentityValue)
        await state.deleteAccount(confirmed: true, expectedIdentity: capturedIdentity)

        let eventValues = await events.values
        let writeIdentity = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(eventValues, [])
        XCTAssertFalse(state.isDeletingAccount)
        XCTAssertEqual(writeIdentity, currentIdentity)
    }

    func testTokenRefreshDoesNotStaleDeletionRetirement() async throws {
        let store = InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        let userCore = UserCore(credentialStore: store)
        _ = try await userCore.restoreCredential()
        let generation = await userCore.accountLifecycleGeneration()
        let snapshot = CurrentUserSnapshot(Self.userView(id: "account-a"))
        let didPublish = await userCore.update(
            snapshot: snapshot,
            expectedAccountLifecycleGeneration: generation
        )
        XCTAssertTrue(didPublish)
        let identityValue = await userCore.currentIdentity()
        let identity = try XCTUnwrap(identityValue)
        _ = await userCore.beginAccountDeletion()
        let tokenGeneration = await userCore.sessionGeneration()
        _ = try await userCore.updateTokenIfSessionGenerationReturningCurrentGeneration(
            token: Token(token: "refreshed-token"),
            expectedGeneration: tokenGeneration
        )

        let retirement = await userCore.retireDeletedSessionIfCurrent(identity)
        let currentToken = await userCore.currentToken()

        XCTAssertEqual(retirement, .complete)
        XCTAssertNil(currentToken)
        XCTAssertNil(try store.load())
    }

    @MainActor
    func testDeleteRequiresConfirmationFreezesDuringRequestAndCurrentFailureCanRetry() async throws {
        let store = InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        let userCore = UserCore(credentialStore: store)
        let deletion = BlockingDeletionRequest()
        let purge = AccountPurgeProbe()
        let retained = try RetainedAccountFiles()
        defer { retained.remove() }
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: { try await deletion.send() },
            accountCleanupTarget: { AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0) },
            appendAccountCleanup: { _ in },
            purgeAccountData: { await purge.purge($0) },
            removeAccountCleanup: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        let identity = try XCTUnwrap(state.currentIdentity)
        let snapshot = try XCTUnwrap(state.snapshot)

        await state.deleteAccount(confirmed: false)
        let countBeforeConfirmation = await deletion.invocationCount
        XCTAssertEqual(countBeforeConfirmation, 0)

        let first = Task { @MainActor in await state.deleteAccount(confirmed: true) }
        await deletion.waitUntilStarted()
        let duplicate = Task { @MainActor in await state.deleteAccount(confirmed: true) }
        await duplicate.value

        XCTAssertTrue(state.isDeletingAccount)
        XCTAssertEqual(state.currentIdentity, identity)
        XCTAssertEqual(state.snapshot, snapshot)
        let readableDuringRequest = await userCore.currentIdentity()
        let writeDuringRequest = await userCore.currentAccountWriteIdentity()
        let countDuringRequest = await deletion.invocationCount
        let admittedRead = await state.admitAccountAction(requiresWrite: false) { true }
        let rejectedWrite = await state.admitAccountAction { true }
        XCTAssertEqual(readableDuringRequest, identity)
        XCTAssertNil(writeDuringRequest)
        XCTAssertEqual(admittedRead, identity)
        XCTAssertNil(rejectedWrite)
        XCTAssertEqual(countDuringRequest, 1)

        await deletion.fail(AccountLifecycleFailure.offline)
        await first.value

        XCTAssertFalse(state.isDeletingAccount)
        XCTAssertEqual(state.displayState, .networkWiring)
        XCTAssertEqual(state.currentIdentity, identity)
        XCTAssertEqual(state.snapshot, snapshot)
        let writeAfterFailure = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(writeAfterFailure, identity)
        XCTAssertEqual(state.toast?.style, .warning)
        XCTAssertEqual(try store.load()?.token, "account-token")
        XCTAssertTrue(retained.allExist)
        let failurePurgeTargets = await purge.targets
        XCTAssertEqual(failurePurgeTargets, [])

        let retry = Task { @MainActor in await state.deleteAccount(confirmed: true) }
        await deletion.waitForInvocationCount(2)
        await deletion.fail(AccountLifecycleFailure.non2xx)
        await retry.value
        let retryCount = await deletion.invocationCount
        XCTAssertEqual(retryCount, 2)
    }

    @MainActor
    func testDeleteSuccessRecordsCapturedTargetThenRetiresBeforePurgeCompletes() async throws {
        let store = InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        let userCore = UserCore(credentialStore: store)
        let events = AccountDeletionEventProbe()
        let purge = BlockingAccountPurge(events: events)
        let teardown = BlockingLocalExitPreparation()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: { await events.record("request") },
            accountCleanupTarget: { AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0) },
            appendAccountCleanup: { target in events.recordSync("journal:\(target.rawValue)") },
            purgeAccountData: { target in try await purge.purge(target) },
            removeAccountCleanup: { target in events.recordSync("remove:\(target.rawValue)") }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        let target = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "account-a")

        await state.deleteAccount(confirmed: true) {
            await events.record("exit")
            await teardown.prepare()
        }
        await teardown.waitUntilStarted()

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.currentIdentity)
        XCTAssertNil(state.snapshot)
        let retiredToken = await userCore.currentToken()
        XCTAssertNil(retiredToken)
        XCTAssertNil(try store.load())
        XCTAssertEqual(Array(events.values.prefix(2)), [
            "request",
            "journal:\(target.rawValue)"
        ])
        let purgeCountBeforeTeardown = await purge.invocationCount
        XCTAssertEqual(purgeCountBeforeTeardown, 0)
        XCTAssertFalse(events.values.contains("remove:\(target.rawValue)"))

        await teardown.finish()
        await purge.waitUntilStarted()
        await purge.finish()
        await purge.waitUntilCompleted()
        for _ in 0..<30 where !events.values.contains("remove:\(target.rawValue)") {
            await Task.yield()
        }
        let values = events.values
        XCTAssertTrue(values.contains("exit"))
        XCTAssertTrue(values.contains("remove:\(target.rawValue)"))
    }

    @MainActor
    func testDeletionCredentialRetirementFailureFailsClosedAndSuppressesRestore() async throws {
        let credentialStore = RetirementFailingCredentialStore(
            token: Token(token: "stale-deleted-account-token")
        )
        let suppression = InMemoryAccountCredentialRestoreSuppression()
        let userCore = UserCore(
            credentialStore: credentialStore,
            restoreSuppression: suppression
        )
        let purge = AccountPurgeProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: {},
            accountCleanupTarget: {
                AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0)
            },
            appendAccountCleanup: { _ in },
            purgeAccountData: { await purge.purge($0) },
            removeAccountCleanup: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        await state.deleteAccount(confirmed: true)
        await purge.waitForInvocationCount(1)

        let currentToken = await userCore.currentToken()
        let currentSnapshot = await userCore.currentSnapshot()
        let currentIdentity = await userCore.currentIdentity()
        let writeIdentity = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.currentIdentity)
        XCTAssertNil(state.snapshot)
        XCTAssertNil(state.toast)
        XCTAssertNil(currentToken)
        XCTAssertNil(currentSnapshot)
        XCTAssertNil(currentIdentity)
        XCTAssertNil(writeIdentity)
        XCTAssertTrue(suppression.isRestoreSuppressed())

        let rebuilt = UserCore(
            credentialStore: credentialStore,
            restoreSuppression: suppression
        )
        do {
            _ = try await rebuilt.restoreCredential()
            XCTFail("suppressed restore must fail closed while credential retirement fails")
        } catch {}
        XCTAssertEqual(credentialStore.loadCount, 1, "suppressed restore never reloads the record")
        let rebuiltToken = await rebuilt.currentToken()
        XCTAssertNil(rebuiltToken)
        XCTAssertTrue(suppression.isRestoreSuppressed())

        credentialStore.allowsDeletion = true
        let restoredToken = try await rebuilt.restoreCredential()
        XCTAssertNil(restoredToken)
        XCTAssertFalse(suppression.isRestoreSuppressed())
        XCTAssertNil(try credentialStore.load())
    }

    @MainActor
    func testPrimarySuppressionAndCredentialRetirementDualFailureUsesDurableFallback() async throws {
        let credentialStore = RetirementFailingCredentialStore(
            token: Token(token: "stale-deleted-account-token")
        )
        let primary = FailingAccountCredentialRestoreSuppression()
        let fallback = InMemoryAccountCredentialRestoreSuppression()
        let suppression = RedundantAccountCredentialRestoreSuppression(
            primary: primary,
            fallback: fallback
        )
        let userCore = UserCore(
            credentialStore: credentialStore,
            restoreSuppression: suppression
        )
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: {},
            appendAccountCleanup: { _ in },
            purgeAccountData: { _ in },
            removeAccountCleanup: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        await state.deleteAccount(confirmed: true)

        XCTAssertEqual(primary.suppressCount, 1)
        XCTAssertTrue(fallback.isRestoreSuppressed())
        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.toast)
        let signedOutToken = await userCore.currentToken()
        XCTAssertNil(signedOutToken)

        let rebuilt = UserCore(
            credentialStore: credentialStore,
            restoreSuppression: suppression
        )
        do {
            _ = try await rebuilt.restoreCredential()
            XCTFail("fallback fence must retire the stale credential before restore")
        } catch {}
        XCTAssertEqual(credentialStore.loadCount, 1, "fenced restore must not load the stale token")

        credentialStore.allowsDeletion = true
        let coordinator = AppAuthSessionCoordinator(userCore: rebuilt) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let generationB = try await coordinator.beginAuthSessionCommit()
        let committedB = await coordinator.commitAuthSession(
            JwtDetail(
                token: "account-b-token",
                tokenType: "Bearer",
                expiresAtUnixSeconds: 4_102_444_800
            ),
            expectedSessionGeneration: generationB
        )
        XCTAssertTrue(committedB)
        XCTAssertFalse(fallback.isRestoreSuppressed())

        let secondRebuild = UserCore(
            credentialStore: credentialStore,
            restoreSuppression: suppression
        )
        let restoredB = try await secondRebuild.restoreCredential()
        XCTAssertEqual(restoredB?.token, "account-b-token")
    }

    @MainActor
    func testTotalRetirementStorageFailureStaysFailClosedAndRetriesOnlyThreeTimes() async throws {
        let credentialStore = RetirementFailingCredentialStore(
            token: Token(token: "stale-deleted-account-token")
        )
        let suppression = RedundantAccountCredentialRestoreSuppression(
            primary: FailingAccountCredentialRestoreSuppression(),
            fallback: FailingAccountCredentialRestoreSuppression()
        )
        let purge = AccountPurgeProbe()
        let state = AppSessionViewState(
            userCore: UserCore(
                credentialStore: credentialStore,
                restoreSuppression: suppression
            ),
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: {},
            appendAccountCleanup: { _ in },
            purgeAccountData: { await purge.purge($0) },
            removeAccountCleanup: { _ in },
            sleep: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        await state.deleteAccount(confirmed: true)
        for _ in 0..<100 where credentialStore.deleteCount < 4 {
            await Task.yield()
        }
        for _ in 0..<20 { await Task.yield() }

        XCTAssertEqual(credentialStore.deleteCount, 4, "one retirement plus three bounded retries")
        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertNil(state.currentIdentity)
        XCTAssertNil(state.toast)
        XCTAssertFalse(state.isDeletingAccount)
        let purgedTargets = await purge.targets
        XCTAssertEqual(purgedTargets, [])
    }

    @MainActor
    func testStaleDeletionResponsesCannotMutateNewerAccountAndSuccessPurgesOnlyCapturedTarget() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        )
        let deletion = BlockingDeletionRequest()
        let purge = AccountPurgeProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: { try await deletion.send() },
            accountCleanupTarget: { AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0) },
            appendAccountCleanup: { _ in },
            purgeAccountData: { await purge.purge($0) },
            removeAccountCleanup: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        let oldTarget = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "account-a")

        let pending = Task { @MainActor in await state.deleteAccount(confirmed: true) }
        await deletion.waitUntilStarted()
        await userCore.update(user: User(id: "account-b"))
        let newerIdentityValue = await userCore.currentIdentity()
        let newerIdentity = try XCTUnwrap(newerIdentityValue)
        await deletion.succeed()
        await pending.value
        await purge.waitForInvocationCount(1)

        let currentIdentity = await userCore.currentIdentity()
        let currentToken = await userCore.currentToken()
        let purgedTargets = await purge.targets
        XCTAssertEqual(currentIdentity, newerIdentity)
        XCTAssertNotNil(currentToken)
        XCTAssertEqual(state.displayState, .networkWiring)
        XCTAssertNil(state.toast)
        XCTAssertEqual(purgedTargets, [oldTarget])
    }

    @MainActor
    func testStaleDeletionFailureIsSilentAndCannotUnfreezeNewerAccount() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        )
        let deletion = BlockingDeletionRequest()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: { try await deletion.send() }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        let pending = Task { @MainActor in await state.deleteAccount(confirmed: true) }
        await deletion.waitUntilStarted()
        await userCore.update(user: User(id: "account-b"))
        let newerIdentity = await userCore.currentIdentity()
        await deletion.fail(AccountLifecycleFailure.offline)
        await pending.value

        let writeIdentity = await userCore.currentAccountWriteIdentity()
        XCTAssertEqual(writeIdentity, newerIdentity)
        XCTAssertNil(state.toast)
        XCTAssertEqual(state.displayState, .networkWiring)
    }

    @MainActor
    func testOldDeletionCompletionCannotOwnNewAccountDeletionFlag() async throws {
        for oldRequestSucceeds in [false, true] {
            let userCore = UserCore(
                credentialStore: InMemoryAccountCredentialStore(
                    token: Token(token: "account-a-token")
                )
            )
            let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
                throw AccountLifecycleFailure.unexpectedRefresh
            }
            let users = AccountUserSequence(ids: ["account-a", "account-b"])
            let requests = ConcurrentDeletionRequestProbe()
            let purges = AccountPurgeProbe()
            let state = AppSessionViewState(
                userCore: userCore,
                loadCurrentUser: { try await users.load() },
                retireSessionForLogout: { try await coordinator.retireSessionForSignOut() },
                sendRetiredSessionSignOut: { _ in },
                deleteAccountRequest: { try await requests.send() },
                accountCleanupTarget: {
                    AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0)
                },
                appendAccountCleanup: { _ in },
                purgeAccountData: { await purges.purge($0) },
                removeAccountCleanup: { _ in }
            )
            await state.waitForBootstrapForTesting()
            await state.waitForCurrentUserRefreshForTesting()

            let oldDeletion = Task { @MainActor in
                await state.deleteAccount(confirmed: true)
            }
            await requests.waitForInvocationCount(1)
            XCTAssertTrue(state.isDeletingAccount)

            await state.logout()
            XCTAssertFalse(state.isDeletingAccount)
            let generationB = try await coordinator.beginAuthSessionCommit()
            let committedB = await coordinator.commitAuthSession(
                JwtDetail(
                    token: "account-b-token",
                    tokenType: "Bearer",
                    expiresAtUnixSeconds: 4_102_444_800
                ),
                expectedSessionGeneration: generationB
            )
            XCTAssertTrue(committedB)
            state.authenticationFlowCompleted()
            await state.waitForCurrentUserRefreshForTesting()
            for _ in 0..<100 where state.currentIdentity?.userID != "account-b" {
                await Task.yield()
            }
            XCTAssertEqual(state.currentIdentity?.userID, "account-b")

            let newDeletion = Task { @MainActor in
                await state.deleteAccount(confirmed: true)
            }
            await requests.waitForInvocationCount(2)
            XCTAssertTrue(state.isDeletingAccount)

            if oldRequestSucceeds {
                await requests.succeed(invocation: 1)
            } else {
                await requests.fail(
                    invocation: 1,
                    error: AccountLifecycleFailure.offline
                )
            }
            await oldDeletion.value

            XCTAssertTrue(state.isDeletingAccount)
            XCTAssertNil(state.toast)
            XCTAssertEqual(state.currentIdentity?.userID, "account-b")

            await requests.fail(
                invocation: 2,
                error: AccountLifecycleFailure.offline
            )
            await newDeletion.value
            XCTAssertFalse(state.isDeletingAccount)
        }
    }

    @MainActor
    func testStaleDeletionWaitsForCapturedLogoutExitBarrierBeforePurging() async throws {
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(
                token: Token(token: "account-a-token")
            )
        )
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw AccountLifecycleFailure.unexpectedRefresh
        }
        let users = AccountUserSequence(ids: ["account-a", "account-b"])
        let deletion = BlockingDeletionRequest()
        let teardown = BlockingLocalExitPreparation()
        let events = AccountDeletionEventProbe()
        let purge = BlockingAccountPurge(events: events)
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await users.load() },
            retireSessionForLogout: { try await coordinator.retireSessionForSignOut() },
            sendRetiredSessionSignOut: { _ in },
            deleteAccountRequest: { try await deletion.send() },
            accountCleanupTarget: {
                AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0)
            },
            appendAccountCleanup: { target in
                events.recordSync("journal:\(target.rawValue)")
            },
            purgeAccountData: { target in try await purge.purge(target) },
            removeAccountCleanup: { target in
                events.recordSync("remove:\(target.rawValue)")
            }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        let targetA = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "account-a")

        let pendingDeletion = Task { @MainActor in
            await state.deleteAccount(confirmed: true)
        }
        await deletion.waitUntilStarted()
        await state.logout {
            await teardown.prepare()
        }
        await teardown.waitUntilStarted()

        let generationB = try await coordinator.beginAuthSessionCommit()
        let committedB = await coordinator.commitAuthSession(
            JwtDetail(
                token: "account-b-token",
                tokenType: "Bearer",
                expiresAtUnixSeconds: 4_102_444_800
            ),
            expectedSessionGeneration: generationB
        )
        XCTAssertTrue(committedB)
        state.authenticationFlowCompleted()
        for _ in 0..<100 where state.currentIdentity?.userID != "account-b" {
            await Task.yield()
        }
        XCTAssertEqual(state.currentIdentity?.userID, "account-b")

        await deletion.succeed()
        await pendingDeletion.value
        for _ in 0..<30 where !events.values.contains("journal:\(targetA.rawValue)") {
            await Task.yield()
        }

        let purgeCountBeforeExit = await purge.invocationCount
        XCTAssertEqual(purgeCountBeforeExit, 0)
        XCTAssertTrue(events.values.contains("journal:\(targetA.rawValue)"))
        XCTAssertFalse(events.values.contains("remove:\(targetA.rawValue)"))
        XCTAssertEqual(state.currentIdentity?.userID, "account-b")

        await teardown.finish()
        await purge.waitUntilStarted()
        await purge.finish()
        await purge.waitUntilCompleted()
        for _ in 0..<30 where !events.values.contains("remove:\(targetA.rawValue)") {
            await Task.yield()
        }

        XCTAssertTrue(events.values.contains("remove:\(targetA.rawValue)"))
        XCTAssertEqual(state.currentIdentity?.userID, "account-b")
    }

    func testCleanupJournalPersistsOnlyOpaqueTargetsCoalescesAndRetriesPartialFailures() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanupJournal-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileURL = root.appendingPathComponent("pending.json")
        let journal = AccountCleanupJournal(fileURL: fileURL)
        let first = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-a")
        let second = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "user-b")

        try journal.append(first)
        try journal.append(first)
        try journal.append(second)

        XCTAssertEqual(Set(journal.pendingTargets()), [first, second])
        let persisted = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertEqual(persisted.components(separatedBy: first.rawValue).count - 1, 1)
        for secret in [
            "user-a", "jwt-secret", "player@example.com", "username",
            "avatar", "invite-code", "apple-token"
        ] {
            XCTAssertFalse(persisted.localizedCaseInsensitiveContains(secret))
        }

        let attempts = AccountCleanupRetryProbe(failing: [second])
        await journal.retryPending { target in try await attempts.purge(target) }

        let attemptedTargets = await attempts.targets
        XCTAssertEqual(Set(attemptedTargets), [first, second])
        XCTAssertEqual(journal.pendingTargets(), [second])
    }

    func testCorruptCleanupJournalFailsClosedWithoutInvokingPurge() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanupJournal-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fileURL = root.appendingPathComponent("pending.json")
        try Data(#"["../../", "not-a-target"]"#.utf8).write(to: fileURL)
        let journal = AccountCleanupJournal(fileURL: fileURL)
        let attempts = AccountCleanupRetryProbe()

        await journal.retryPending { target in try await attempts.purge(target) }

        XCTAssertEqual(journal.pendingTargets(), [])
        let attemptedTargets = await attempts.targets
        XCTAssertEqual(attemptedTargets, [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
    }

    @MainActor
    func testJournalWriteFailureStillRetiresAndFallbackUsesOnlyCapturedTarget() async throws {
        let store = InMemoryAccountCredentialStore(token: Token(token: "account-token"))
        let userCore = UserCore(credentialStore: store)
        let purge = AccountPurgeProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { Self.userView(id: "account-a") },
            deleteAccountRequest: {},
            accountCleanupTarget: { AnalysisSessionStore.accountCleanupTarget(ownerUserID: $0) },
            appendAccountCleanup: { _ in throw CocoaError(.fileWriteNoPermission) },
            purgeAccountData: { await purge.purge($0) },
            removeAccountCleanup: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        let target = AnalysisSessionStore.accountCleanupTarget(ownerUserID: "account-a")

        await state.deleteAccount(confirmed: true)
        await purge.waitForInvocationCount(1)

        XCTAssertEqual(state.displayState, .loginRequired)
        let retiredToken = await userCore.currentToken()
        let purgedTargets = await purge.targets
        XCTAssertNil(retiredToken)
        XCTAssertNil(try store.load())
        XCTAssertEqual(purgedTargets, [target])
    }

    fileprivate static func userView(id: String) -> UserView {
        UserView(
            id: id,
            username: "player",
            email: "player@example.com",
            appleLinked: false,
            hasPassword: true,
            creditBalance: 10,
            createdAt: "2026-07-19T00:00:00Z",
            updatedAt: "2026-07-19T00:00:00Z"
        )
    }
}

private enum AccountLifecycleFailure: Error {
    case unexpectedRefresh
    case offline
    case non2xx
    case retirement
}

private enum LogoutTransportOutcome: Sendable, CustomStringConvertible {
    case success
    case timeout
    case offline
    case non2xx
    case cancelled

    static let failures: [Self] = [.timeout, .offline, .non2xx, .cancelled]

    var description: String {
        switch self {
        case .success: "success"
        case .timeout: "timeout"
        case .offline: "offline"
        case .non2xx: "non2xx"
        case .cancelled: "cancelled"
        }
    }
}

private actor LogoutRetirementProbe {
    private let coordinator: AppAuthSessionCoordinator
    private(set) var invocationCount = 0

    init(coordinator: AppAuthSessionCoordinator) {
        self.coordinator = coordinator
    }

    func retire() async throws -> LogoutRetirementResult? {
        invocationCount += 1
        return try await coordinator.retireSessionForSignOut()
    }
}

private actor LogoutTransportProbe {
    private let outcome: LogoutTransportOutcome
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var completionWaiters: [CheckedContinuation<Void, Never>] = []
    private var finishContinuation: CheckedContinuation<Void, Never>?
    private(set) var invocationCount = 0
    private(set) var didComplete = false

    init(outcome: LogoutTransportOutcome) {
        self.outcome = outcome
    }

    func send(_ authorization: RetiredSessionAuthorization) async throws {
        invocationCount += 1
        startWaiters.forEach { $0.resume() }
        startWaiters.removeAll()
        await withCheckedContinuation { finishContinuation = $0 }
        didComplete = true
        completionWaiters.forEach { $0.resume() }
        completionWaiters.removeAll()
        switch outcome {
        case .success:
            return
        case .timeout:
            throw URLError(.timedOut)
        case .offline:
            throw URLError(.notConnectedToInternet)
        case .non2xx:
            throw AccountLifecycleFailure.non2xx
        case .cancelled:
            throw CancellationError()
        }
    }

    func waitUntilStarted() async {
        while invocationCount == 0 {
            await withCheckedContinuation { startWaiters.append($0) }
        }
    }

    func finish() {
        finishContinuation?.resume()
        finishContinuation = nil
    }

    func waitUntilCompleted() async {
        while !didComplete {
            await withCheckedContinuation { completionWaiters.append($0) }
        }
    }
}

private actor BlockingLocalExitPreparation {
    private var startedWaiters: [CheckedContinuation<Void, Never>] = []
    private var finishContinuation: CheckedContinuation<Void, Never>?
    private(set) var invocationCount = 0

    func prepare() async {
        invocationCount += 1
        startedWaiters.forEach { $0.resume() }
        startedWaiters.removeAll()
        await withCheckedContinuation { finishContinuation = $0 }
    }

    func waitUntilStarted() async {
        while finishContinuation == nil {
            await withCheckedContinuation { startedWaiters.append($0) }
        }
    }

    func finish() {
        finishContinuation?.resume()
        finishContinuation = nil
    }
}

private actor LocalExitPreparationProbe {
    private(set) var invocationCount = 0
    var didPrepare: Bool { invocationCount > 0 }

    func prepare() {
        invocationCount += 1
    }
}

private actor CurrentUserGate {
    private var startedWaiters: [CheckedContinuation<Void, Never>] = []
    private var resultContinuation: CheckedContinuation<UserView, Error>?

    func load() async throws -> UserView {
        startedWaiters.forEach { $0.resume() }
        startedWaiters.removeAll()
        return try await withCheckedThrowingContinuation { resultContinuation = $0 }
    }

    func waitUntilStarted() async {
        while resultContinuation == nil {
            await withCheckedContinuation { startedWaiters.append($0) }
        }
    }

    func succeed(with view: UserView) {
        resultContinuation?.resume(returning: view)
        resultContinuation = nil
    }
}

private actor BlockingRetirementApplication {
    private var startedWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func block() async {
        startedWaiters.forEach { $0.resume() }
        startedWaiters.removeAll()
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilBlocked() async {
        while releaseContinuation == nil {
            await withCheckedContinuation { startedWaiters.append($0) }
        }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor AccountUserSequence {
    private var ids: [String]

    init(ids: [String]) {
        self.ids = ids
    }

    func load() throws -> UserView {
        guard !ids.isEmpty else { throw AccountLifecycleFailure.unexpectedRefresh }
        return AccountLifecycleTests.userView(id: ids.removeFirst())
    }
}

private actor NoticeFetchProbe {
    private let notice: CreditNoticeView?
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var invocationCount = 0

    init(notice: CreditNoticeView? = nil) {
        self.notice = notice
    }

    func fetch() -> CreditNoticeView? {
        invocationCount += 1
        waiters.forEach { $0.resume() }
        waiters.removeAll()
        return notice
    }

    func waitForInvocationCount(_ count: Int) async {
        while invocationCount < count {
            await withCheckedContinuation { waiters.append($0) }
        }
    }
}

private actor BlockingDeletionRequest {
    private var result: CheckedContinuation<Void, Error>?
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var invocationCount = 0

    func send() async throws {
        invocationCount += 1
        let ready = waiters.filter { invocationCount >= $0.0 }
        waiters.removeAll { invocationCount >= $0.0 }
        ready.forEach { $0.1.resume() }
        try await withCheckedThrowingContinuation { result = $0 }
    }

    func waitUntilStarted() async {
        await waitForInvocationCount(1)
    }

    func waitForInvocationCount(_ count: Int) async {
        if invocationCount >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func succeed() {
        result?.resume()
        result = nil
    }

    func fail(_ error: any Error) {
        result?.resume(throwing: error)
        result = nil
    }
}

private actor ConcurrentDeletionRequestProbe {
    private var continuations: [Int: CheckedContinuation<Void, Error>] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var invocationCount = 0

    func send() async throws {
        invocationCount += 1
        let invocation = invocationCount
        let ready = waiters.filter { invocationCount >= $0.0 }
        waiters.removeAll { invocationCount >= $0.0 }
        ready.forEach { $0.1.resume() }
        try await withCheckedThrowingContinuation { continuations[invocation] = $0 }
    }

    func waitForInvocationCount(_ count: Int) async {
        if invocationCount >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func succeed(invocation: Int) {
        continuations.removeValue(forKey: invocation)?.resume()
    }

    func fail(invocation: Int, error: any Error) {
        continuations.removeValue(forKey: invocation)?.resume(throwing: error)
    }
}

private final class AccountDeletionEventProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    var values: [String] { lock.withLock { storage } }

    func record(_ value: String) async {
        recordSync(value)
    }

    func recordSync(_ value: String) {
        lock.withLock { storage.append(value) }
    }
}

private actor BlockingAccountPurge {
    private let events: AccountDeletionEventProbe
    private var startedWaiters: [CheckedContinuation<Void, Never>] = []
    private var completionWaiters: [CheckedContinuation<Void, Never>] = []
    private var finishContinuation: CheckedContinuation<Void, Never>?
    private(set) var invocationCount = 0
    private(set) var didComplete = false

    init(events: AccountDeletionEventProbe) {
        self.events = events
    }

    func purge(_ target: AnalysisAccountCleanupTarget) async throws {
        invocationCount += 1
        await events.record("purge:\(target.rawValue)")
        startedWaiters.forEach { $0.resume() }
        startedWaiters.removeAll()
        await withCheckedContinuation { finishContinuation = $0 }
        didComplete = true
        completionWaiters.forEach { $0.resume() }
        completionWaiters.removeAll()
    }

    func waitUntilStarted() async {
        while finishContinuation == nil {
            await withCheckedContinuation { startedWaiters.append($0) }
        }
    }

    func finish() {
        finishContinuation?.resume()
        finishContinuation = nil
    }

    func waitUntilCompleted() async {
        while !didComplete {
            await withCheckedContinuation { completionWaiters.append($0) }
        }
    }
}

private actor AccountPurgeProbe {
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var targets: [AnalysisAccountCleanupTarget] = []

    func purge(_ target: AnalysisAccountCleanupTarget) {
        targets.append(target)
        let ready = waiters.filter { targets.count >= $0.0 }
        waiters.removeAll { targets.count >= $0.0 }
        ready.forEach { $0.1.resume() }
    }

    func waitForInvocationCount(_ count: Int) async {
        if targets.count >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }
}

private actor AccountCleanupRetryProbe {
    private let failing: Set<AnalysisAccountCleanupTarget>
    private(set) var targets: [AnalysisAccountCleanupTarget] = []

    init(failing: Set<AnalysisAccountCleanupTarget> = []) {
        self.failing = failing
    }

    func purge(_ target: AnalysisAccountCleanupTarget) throws {
        targets.append(target)
        if failing.contains(target) {
            throw AccountLifecycleFailure.offline
        }
    }
}

private final class RetirementFailingCredentialStore: AccountCredentialStore,
    @unchecked Sendable {
    private let lock = NSLock()
    private var token: Token?
    private var deletionIsAllowed = false
    private var loadCountValue = 0
    private var deleteCountValue = 0

    init(token: Token) {
        self.token = token
    }

    var allowsDeletion: Bool {
        get { lock.withLock { deletionIsAllowed } }
        set { lock.withLock { deletionIsAllowed = newValue } }
    }

    var loadCount: Int { lock.withLock { loadCountValue } }
    var deleteCount: Int { lock.withLock { deleteCountValue } }

    func load() throws -> Token? {
        lock.withLock {
            loadCountValue += 1
            return token
        }
    }

    func save(_ token: Token) throws {
        lock.withLock { self.token = token }
    }

    func delete() throws {
        try lock.withLock {
            deleteCountValue += 1
            guard deletionIsAllowed else {
                throw AccountCredentialStoreError.credentialRetirementFailed(
                    deleteStatus: errSecInteractionNotAllowed,
                    invalidationStatus: errSecInteractionNotAllowed
                )
            }
            token = nil
        }
    }
}

private final class FailingAccountCredentialRestoreSuppression:
    AccountCredentialRestoreSuppressing, @unchecked Sendable {
    private let lock = NSLock()
    private var suppressCountValue = 0

    var suppressCount: Int { lock.withLock { suppressCountValue } }

    func isRestoreSuppressed() -> Bool { false }

    func suppressRestore() throws {
        lock.withLock { suppressCountValue += 1 }
        throw CocoaError(.fileWriteNoPermission)
    }

    func clearRestoreSuppression() {}
}

private final class KeychainQueryCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var storedQuery: NSDictionary?

    var query: NSDictionary? { lock.withLock { storedQuery } }

    func record(_ query: NSDictionary) {
        lock.withLock { storedQuery = query }
    }
}

private struct RetainedAccountFiles {
    private let root: URL
    private let urls: [URL]

    init() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("AccountLifecycleTests-\(UUID().uuidString)", isDirectory: true)
        root = rootURL
        urls = ["Sessions", "Clips", "thumbnails", "drafts"].map {
            rootURL.appendingPathComponent($0, isDirectory: false)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for url in urls {
            try Data([1]).write(to: url)
        }
    }

    var allExist: Bool {
        urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
