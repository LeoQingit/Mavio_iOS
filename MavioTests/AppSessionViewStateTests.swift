import Combine
import XCTest
import MavioNetwork
@testable import Mavio

final class AppSessionViewStateTests: XCTestCase {
    @MainActor
    func testRealIdentityStartsNoticePollingAndAuthenticationExitStopsIt() async throws {
        let currentUser = CurrentUserLoadProbe()
        let notices = AppSessionNoticeFetchProbe()
        let noticeCoordinator = CreditsNoticeCoordinator(
            fetchNotice: { await notices.fetch() },
            markRead: { _ in },
            refreshCurrentUser: {},
            sleepUntil: { _ in try await Task.sleep(for: .seconds(30)) }
        )
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await currentUser.load() },
            creditsNoticeCoordinator: noticeCoordinator
        )
        noticeCoordinator.setSceneActivity(.active)
        await state.waitForBootstrapForTesting()
        await currentUser.waitForInvocationCount(1)
        let countBeforeIdentity = await notices.count()
        XCTAssertEqual(countBeforeIdentity, 0)

        await currentUser.succeed(with: userView(id: "real-user"))
        await state.waitForCurrentUserRefreshForTesting()
        await notices.waitForInvocationCount(1)

        state.authenticationFlowExited()
        noticeCoordinator.setSceneActivity(.active)
        for _ in 0..<20 { await Task.yield() }
        let countAfterExit = await notices.count()
        XCTAssertEqual(countAfterExit, 1)
    }

    @MainActor
    func testNoCredentialRoutesToAuthenticationWithoutLoadingCurrentUser() async throws {
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: UserCore(credentialStore: InMemoryAccountCredentialStore()),
            loadCurrentUser: { try await probe.load() }
        )

        await state.waitForBootstrapForTesting()

        XCTAssertEqual(state.displayState, .loginRequired)
        let invocationCount = await probe.invocationCount
        XCTAssertEqual(invocationCount, 0)
    }

    @MainActor
    func testCommittedTokenWaitsForExplicitAuthenticationFlowCompletion() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient }
        )
        await state.waitForBootstrapForTesting()

        await userCore.update(token: Token(token: "committed"))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(state.displayState, .loginRequired)

        state.authenticationFlowCompleted()
        for _ in 0..<20 where state.displayState != .networkWiring { await Task.yield() }
        XCTAssertEqual(state.displayState, .networkWiring)
    }

    @MainActor
    func testRegistrationCommitPrefetchesSharedCurrentUserWhileHoldingSuccessRoute() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "committed"))

        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        XCTAssertEqual(state.displayState, .loginRequired)
        await probe.waitForInvocationCount(1)

        await probe.succeed(with: userView(id: "registered", username: "player"))
        await state.waitForCurrentUserRefreshForTesting()
        XCTAssertEqual(state.snapshot?.id, "registered")
        XCTAssertEqual(state.displayState, .loginRequired)

        state.authenticationFlowCompleted()
        for _ in 0..<100 where state.displayState != .networkWiring { await Task.yield() }

        XCTAssertEqual(state.displayState, .networkWiring)
        let invocationCount = await probe.invocationCount
        XCTAssertEqual(invocationCount, 1)
    }

    @MainActor
    func testRegistrationReferralRedemptionPublishesReturnedUserForCurrentGeneration() async {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "committed"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        let redeemed = userView(id: "registered", username: "redeemed", balance: 25)

        let published = await state.publishRegistrationReferralRedemption(redeemed)

        XCTAssertTrue(published)
        XCTAssertEqual(state.snapshot, CurrentUserSnapshot(redeemed))
        XCTAssertEqual(state.currentUser.username, "@redeemed")
        XCTAssertEqual(state.currentUser.creditBalance, 25)
    }

    @MainActor
    func testRegistrationReferralRedemptionRejectsSupersededSessionGeneration() async {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "registration-session"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        await userCore.clearSession()
        await userCore.update(token: Token(token: "new-session"))

        let published = await state.publishRegistrationReferralRedemption(
            userView(id: "stale-registration")
        )

        XCTAssertFalse(published)
        XCTAssertNil(state.snapshot)
        XCTAssertEqual(state.currentUser, .placeholder)
    }

    @MainActor
    func testRegistrationReferralResponseWinsOverOlderRegistrationPrefetch() async {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let currentUser = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await currentUser.load() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "registration-session"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        await currentUser.waitForInvocationCount(1)

        let publishTask = Task { @MainActor in
            await state.publishRegistrationReferralRedemption(
                userView(id: "registered", username: "redeemed", balance: 25)
            )
        }
        for _ in 0..<20 { await Task.yield() }
        await currentUser.succeed(
            with: userView(id: "registered", username: "prefetch", balance: 0)
        )
        let published = await publishTask.value
        await state.waitForCurrentUserRefreshForTesting()

        XCTAssertTrue(published)
        XCTAssertEqual(state.currentUser.username, "@redeemed")
        XCTAssertEqual(state.currentUser.creditBalance, 25)
    }

    @MainActor
    func testCancelledRegistrationReferralPublicationCannotWriteReturnedUser() async {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let currentUser = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await currentUser.load() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "registration-session"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        await currentUser.waitForInvocationCount(1)

        let publishTask = Task { @MainActor in
            await state.publishRegistrationReferralRedemption(
                userView(id: "registered", username: "redeemed", balance: 25)
            )
        }
        for _ in 0..<20 { await Task.yield() }
        publishTask.cancel()
        await currentUser.succeed(
            with: userView(id: "registered", username: "prefetch", balance: 0)
        )
        let published = await publishTask.value

        XCTAssertFalse(published)
        XCTAssertNil(state.snapshot)
        let authoritative = await userCore.currentSnapshot()
        XCTAssertNotEqual(authoritative?.username, "redeemed")
    }

    @MainActor
    func testCancellationAtRegistrationReferralSnapshotAdmissionRejectsWriteAtomically() async {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let admission = RoutePublicationGate(blockingInvocation: 1)
        let initial = userView(id: "registered", username: "prefetch", balance: 0)
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { initial },
            prepareRegistrationReferralPublication: { await admission.prepare() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "registration-session"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        await state.waitForCurrentUserRefreshForTesting()

        let publishTask = Task { @MainActor in
            await state.publishRegistrationReferralRedemption(
                userView(id: "registered", username: "redeemed", balance: 25)
            )
        }
        await admission.waitUntilBlocked()
        publishTask.cancel()
        await admission.release()
        let published = await publishTask.value

        XCTAssertFalse(published)
        XCTAssertEqual(state.currentUser.username, "@prefetch")
        let authoritative = await userCore.currentSnapshot()
        XCTAssertEqual(authoritative?.username, "prefetch")
    }

    @MainActor
    func testTerminalInvalidationEndsHeldRegistrationSuccessRoute() async throws {
        let center = NotificationCenter()
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            notificationCenter: center,
            userCore: userCore,
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "committed"))
        let held = await state.registrationFlowCommitted()
        XCTAssertTrue(held)
        let resetGeneration = state.authenticationResetGeneration
        let lifecycleGeneration = await userCore.accountLifecycleGeneration()

        center.post(
            name: UserCore.loginRequiredNotification,
            object: nil,
            userInfo: [
                UserCore.loginRequiredNotificationValueKey: true,
                UserCore.sessionChangeReasonNotificationValueKey:
                    UserSessionChangeReason.terminalInvalidation.rawValue,
                UserCore.accountLifecycleGenerationNotificationValueKey:
                    lifecycleGeneration
            ]
        )
        for _ in 0..<100 where state.authenticationResetGeneration == resetGeneration {
            await Task.yield()
        }

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertEqual(state.authenticationResetGeneration, resetGeneration + 1)
        XCTAssertEqual(state.toast?.text, "Your session has expired. Please log in again.")
    }

    @MainActor
    func testLoginRequiredNotificationWithoutValidLifecycleGenerationIsIgnored() async throws {
        for invalidGeneration: Any? in [nil, "not-a-generation", NSNumber(value: 1.5), true] {
            let center = NotificationCenter()
            let userCore = restoredUserCore()
            let state = AppSessionViewState(
                notificationCenter: center,
                userCore: userCore,
                loadCurrentUser: { throw TestFailure.transient }
            )
            await state.waitForBootstrapForTesting()
            XCTAssertEqual(state.displayState, .networkWiring)
            var userInfo: [String: Any] = [
                UserCore.loginRequiredNotificationValueKey: true
            ]
            if let invalidGeneration {
                userInfo[UserCore.accountLifecycleGenerationNotificationValueKey] =
                    invalidGeneration
            }

            center.post(
                name: UserCore.loginRequiredNotification,
                object: nil,
                userInfo: userInfo
            )
            for _ in 0..<20 { await Task.yield() }

            XCTAssertEqual(state.displayState, .networkWiring)
        }
    }

    @MainActor
    func testLateAuthenticationCompletionCannotRestoreMainAfterAccountExit() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let routeGate = RoutePublicationGate(blockingInvocation: 1)
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient },
            prepareAuthenticatedRoutePublication: { await routeGate.prepare() }
        )
        await state.waitForBootstrapForTesting()
        await userCore.update(token: Token(token: "committed"))

        state.authenticationFlowCompleted()
        await routeGate.waitUntilBlocked()
        await userCore.clearSession()
        state.authenticationFlowExited()
        await routeGate.release()
        for _ in 0..<20 { await Task.yield() }

        XCTAssertEqual(state.displayState, .loginRequired)
    }

    @MainActor
    func testLateBootstrapCannotRestoreMainAfterTerminalInvalidation() async throws {
        let userCore = restoredUserCore()
        let routeGate = RoutePublicationGate(blockingInvocation: 1)
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient },
            prepareAuthenticatedRoutePublication: { await routeGate.prepare() },
            sleep: { _ in try await Task.sleep(for: .seconds(30)) }
        )
        await routeGate.waitUntilBlocked()
        let tokenGeneration = await userCore.sessionGeneration()

        _ = try await userCore
            .clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
                tokenGeneration
            )
        await routeGate.release()
        await state.waitForBootstrapForTesting()
        for _ in 0..<20 where state.displayState != .loginRequired { await Task.yield() }

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertEqual(state.toast?.text, "Your session has expired. Please log in again.")
    }

    @MainActor
    func testLateNonRequiredNotificationCannotRestoreMainAfterExplicitExit() async throws {
        let center = NotificationCenter()
        let routeGate = RoutePublicationGate(blockingInvocation: 2)
        let userCore = restoredUserCore()
        let state = AppSessionViewState(
            notificationCenter: center,
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient },
            prepareAuthenticatedRoutePublication: { await routeGate.prepare() }
        )
        await state.waitForBootstrapForTesting()
        XCTAssertEqual(state.displayState, .networkWiring)
        let lifecycleGeneration = await userCore.accountLifecycleGeneration()

        center.post(
            name: UserCore.loginRequiredNotification,
            object: nil,
            userInfo: [
                UserCore.loginRequiredNotificationValueKey: false,
                UserCore.accountLifecycleGenerationNotificationValueKey:
                    lifecycleGeneration
            ]
        )
        await routeGate.waitUntilBlocked()
        state.authenticationFlowExited()
        await routeGate.release()
        for _ in 0..<20 { await Task.yield() }

        XCTAssertEqual(state.displayState, .loginRequired)
    }

    @MainActor
    func testRestoredCredentialRoutesToMainImmediatelyWithExactPlaceholder() async throws {
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )

        await state.waitForBootstrapForTesting()

        XCTAssertEqual(state.displayState, .networkWiring)
        XCTAssertEqual(state.currentUser, .placeholder)
        XCTAssertEqual(state.currentUser.avatarAssetName, "avatar_default")
        XCTAssertEqual(state.currentUser.username, "@Volosophy")
        XCTAssertEqual(state.currentUser.inviteCode, "")
        XCTAssertEqual(state.currentUser.creditBalance, 0)
        XCTAssertEqual(state.currentUser.sessions, 0)
        XCTAssertEqual(state.currentUser.clips, 0)
        XCTAssertEqual(state.currentUser.reviewSavedSeconds, 0)
        await probe.waitForInvocationCount(1)
    }

    @MainActor
    func testSuccessfulCurrentUserLoadPublishesSnapshotAndIdentity() async throws {
        let userCore = restoredUserCore()
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        await probe.succeed(with: userView(id: "real-user", username: "alice", balance: 42))
        await state.waitForCurrentUserRefreshForTesting()

        XCTAssertEqual(state.snapshot?.id, "real-user")
        XCTAssertEqual(state.currentUser.username, "@alice")
        XCTAssertEqual(state.currentUser.creditBalance, 42)
        XCTAssertEqual(state.accountPresentation(sessions: []).creditBalance, 42)
        let identity = await userCore.currentIdentity()
        XCTAssertEqual(identity?.userID, "real-user")
        XCTAssertEqual(state.currentIdentity, identity)
    }

    @MainActor
    func testCompetingSessionStateRestoreCannotLeaveVisibleStateOnPlaceholder() async throws {
        let userCore = restoredUserCore()
        let visibleLoad = CurrentUserLoadProbe()
        let visibleState = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await visibleLoad.load() }
        )
        await visibleState.waitForBootstrapForTesting()
        await visibleLoad.waitForInvocationCount(1)

        let competingLoad = CurrentUserLoadProbe()
        let competingState = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await competingLoad.load() }
        )
        await competingState.waitForBootstrapForTesting()
        await competingLoad.waitForInvocationCount(1)

        let currentUser = userView(
            id: "real-user",
            username: "alice",
            balance: 60
        )
        await visibleLoad.succeed(with: currentUser)
        await visibleLoad.waitForInvocationCount(2)
        await competingLoad.succeed(with: currentUser)
        await competingState.waitForCurrentUserRefreshForTesting()
        await visibleLoad.succeed(with: currentUser)
        await visibleState.waitForCurrentUserRefreshForTesting()

        XCTAssertEqual(visibleState.snapshot?.id, "real-user")
        XCTAssertEqual(visibleState.currentUser.username, "@alice")
        XCTAssertEqual(visibleState.currentUser.creditBalance, 60)
        withExtendedLifetime(competingState) {}
    }

    @MainActor
    func testStaleCurrentUserResponseCannotPublishIntoNewLifecycle() async throws {
        let userCore = restoredUserCore()
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        _ = try await userCore.restoreCredential()
        await probe.succeed(with: userView(id: "stale-user"))
        await probe.waitForInvocationCount(2)

        XCTAssertNil(state.snapshot)
        await probe.succeed(with: userView(id: "fresh-user"))
        await state.waitForCurrentUserRefreshForTesting()

        XCTAssertEqual(state.snapshot?.id, "fresh-user")
        let identity = await userCore.currentIdentity()
        XCTAssertEqual(identity?.userID, "fresh-user")
    }

    @MainActor
    func testConcurrentRefreshCallersJoinOneCurrentUserRequest() async throws {
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        async let first = state.refreshCurrentUser()
        async let second = state.refreshCurrentUser()
        for _ in 0..<20 { await Task.yield() }
        let invocationCountBeforeRelease = await probe.invocationCount
        XCTAssertEqual(invocationCountBeforeRelease, 1)

        await probe.succeed(with: userView(id: "shared-user"))
        let results = await (first, second)
        XCTAssertEqual(results.0, true)
        XCTAssertEqual(results.1, true)
        let invocationCountAfterRelease = await probe.invocationCount
        XCTAssertEqual(invocationCountAfterRelease, 1)
    }

    @MainActor
    func testJoinedSuccessfulRefreshPublishesPresentationExactlyOnce() async throws {
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        var publications: [CurrentUserSnapshot] = []
        let observation = state.$snapshot.dropFirst().compactMap { $0 }.sink {
            publications.append($0)
        }
        defer { observation.cancel() }
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        async let first = state.refreshCurrentUser()
        async let second = state.refreshCurrentUser()
        for _ in 0..<20 { await Task.yield() }
        await probe.succeed(with: userView(id: "one-publication"))
        _ = await (first, second)

        XCTAssertEqual(publications.map(\.id), ["one-publication"])
    }

    @MainActor
    func testJoinedTerminalRefreshPresentsExpiryToastExactlyOnce() async throws {
        let userCore = restoredUserCore()
        let probe = CurrentUserLoadProbe()
        let sleeper = ToastSleepProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        async let first = state.refreshCurrentUser()
        async let second = state.refreshCurrentUser()
        for _ in 0..<20 { await Task.yield() }

        let tokenGeneration = await userCore.sessionGeneration()
        _ = try await userCore
            .clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
                tokenGeneration
            )
        await probe.fail(with: TestFailure.transient)
        _ = await (first, second)
        await sleeper.waitForInvocationCount(1)

        let toastPresentationCount = await sleeper.invocationCount
        XCTAssertEqual(toastPresentationCount, 1)
        XCTAssertEqual(state.toast?.text, "Your session has expired. Please log in again.")
    }

    @MainActor
    func testJoinedTransientRefreshUsesInitiatingFeedbackAndPresentsToastExactlyOnce() async throws {
        let probe = CurrentUserLoadProbe()
        let sleeper = ToastSleepProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        await probe.succeed(with: userView(id: "real-user"))
        await state.waitForCurrentUserRefreshForTesting()

        async let initiating = state.refreshCurrentUser(feedback: .accountAdmission)
        await probe.waitForInvocationCount(2)
        async let joined = state.refreshCurrentUser(feedback: .profile)
        for _ in 0..<20 { await Task.yield() }
        await probe.fail(with: TestFailure.transient)
        _ = await (initiating, joined)
        await sleeper.waitForInvocationCount(1)

        let toastPresentationCount = await sleeper.invocationCount
        XCTAssertEqual(toastPresentationCount, 1)
        XCTAssertEqual(
            state.toast?.text,
            "Still loading your account. Please try again."
        )
    }

    @MainActor
    func testJWTRefreshDoesNotInvalidateCurrentUserLifecycleFlight() async throws {
        let userCore = restoredUserCore()
        let probe = CurrentUserLoadProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        let tokenGeneration = await userCore.sessionGeneration()

        _ = try await userCore.updateTokenIfSessionGenerationReturningCurrentGeneration(
            token: Token(token: "refreshed"),
            expectedGeneration: tokenGeneration
        )
        await probe.succeed(with: userView(id: "real-user"))
        await state.waitForCurrentUserRefreshForTesting()

        XCTAssertEqual(state.snapshot?.id, "real-user")
        let identity = await userCore.currentIdentity()
        XCTAssertEqual(identity?.userID, "real-user")
    }

    @MainActor
    func testSameLifecycleRefreshRejectsDifferentUserIDAndPreservesSnapshot() async throws {
        let probe = SequencedCurrentUserLoadProbe([
            .success(userView(id: "account-a", username: "alice", balance: 9)),
            .success(userView(id: "account-b", username: "mallory", balance: 999))
        ])
        let userCore = restoredUserCore()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        let refreshed = await state.refreshCurrentUser()
        let identity = await userCore.currentIdentity()

        XCTAssertFalse(refreshed)
        XCTAssertEqual(state.snapshot?.id, "account-a")
        XCTAssertEqual(state.currentUser.username, "@alice")
        XCTAssertEqual(state.currentUser.creditBalance, 9)
        XCTAssertEqual(identity?.userID, "account-a")
    }

    @MainActor
    func testTransientFailurePreservesRealSnapshotAndShowsProfileToast() async throws {
        let userCore = restoredUserCore()
        let probe = SequencedCurrentUserLoadProbe([
            .success(userView(id: "real-user", balance: 9)),
            .failure(TestFailure.transient)
        ])
        let sleeper = ToastSleepProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        let refreshed = await state.refreshCurrentUser()
        XCTAssertFalse(refreshed)

        XCTAssertEqual(state.snapshot?.creditBalance, 9)
        XCTAssertEqual(state.toast?.text, "Unable to refresh profile")
        XCTAssertEqual(state.toast?.style, .warning)
        XCTAssertEqual(state.displayState, .networkWiring)
    }

    @MainActor
    func testTerminalInvalidationReturnsToAuthAndShowsOnlyExpiryToast() async throws {
        let userCore = restoredUserCore()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: {
                let terminalGeneration = await userCore.sessionGeneration()
                _ = try await userCore
                    .clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(
                        terminalGeneration
                    )
                throw TestFailure.transient
            },
            sleep: { _ in try await Task.sleep(for: .seconds(30)) }
        )

        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertEqual(state.toast?.text, "Your session has expired. Please log in again.")
        XCTAssertNil(state.snapshot)
        XCTAssertNil(state.currentIdentity)
    }

    @MainActor
    func testManualAndSupersededRetirementDoNotShowExpiryToast() async throws {
        for reason in [UserSessionChangeReason.logout, .superseded] {
            let center = NotificationCenter()
            let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
            let state = AppSessionViewState(
                notificationCenter: center,
                userCore: userCore,
                loadCurrentUser: { throw TestFailure.transient }
            )
            await state.waitForBootstrapForTesting()
            let lifecycleGeneration = await userCore.accountLifecycleGeneration()

            center.post(
                name: UserCore.loginRequiredNotification,
                object: nil,
                userInfo: [
                    UserCore.loginRequiredNotificationValueKey: true,
                    UserCore.sessionChangeReasonNotificationValueKey: reason.rawValue,
                    UserCore.accountLifecycleGenerationNotificationValueKey:
                        lifecycleGeneration
                ]
            )
            await Task.yield()

            XCTAssertNil(state.toast, reason.rawValue)
        }
    }

    @MainActor
    func testDelayedOldLogoutNotificationCannotClearNewLifecycleButCurrentGenerationStillApplies() async throws {
        let center = NotificationCenter()
        let userCore = restoredUserCore()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw TestFailure.transient
        }
        let users = SequencedCurrentUserLoadProbe([
            .success(userView(id: "account-a")),
            .success(userView(id: "account-b"))
        ])
        let state = AppSessionViewState(
            notificationCenter: center,
            userCore: userCore,
            loadCurrentUser: { try await users.load() },
            retireSessionForLogout: { try await coordinator.retireSessionForSignOut() },
            sendRetiredSessionSignOut: { _ in }
        )
        await state.waitForBootstrapForTesting()
        await state.waitForCurrentUserRefreshForTesting()
        XCTAssertEqual(state.snapshot?.id, "account-a")

        await state.logout()
        let oldLogoutGeneration = await userCore.accountLifecycleGeneration()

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
        let accountBGeneration = await userCore.accountLifecycleGeneration()
        XCTAssertNotEqual(accountBGeneration, oldLogoutGeneration)

        center.post(
            name: UserCore.loginRequiredNotification,
            object: nil,
            userInfo: [
                UserCore.loginRequiredNotificationValueKey: true,
                UserCore.sessionChangeReasonNotificationValueKey:
                    UserSessionChangeReason.logout.rawValue,
                UserCore.accountLifecycleGenerationNotificationValueKey:
                    oldLogoutGeneration
            ]
        )
        for _ in 0..<50 { await Task.yield() }

        XCTAssertEqual(state.displayState, .networkWiring)
        XCTAssertEqual(state.snapshot?.id, "account-b")

        center.post(
            name: UserCore.loginRequiredNotification,
            object: nil,
            userInfo: [
                UserCore.loginRequiredNotificationValueKey: true,
                UserCore.sessionChangeReasonNotificationValueKey:
                    UserSessionChangeReason.terminalInvalidation.rawValue,
                UserCore.accountLifecycleGenerationNotificationValueKey:
                    accountBGeneration
            ]
        )
        for _ in 0..<50 where state.displayState != .loginRequired { await Task.yield() }

        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertEqual(state.toast?.text, "Your session has expired. Please log in again.")
    }

    @MainActor
    func testToastClearsAfterTwoSecondsAndReplacementCancelsOldSleep() async throws {
        let sleeper = ToastSleepProbe()
        let state = AppSessionViewState(
            userCore: UserCore(credentialStore: InMemoryAccountCredentialStore()),
            loadCurrentUser: { throw TestFailure.transient },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()

        state.presentToast(text: "first", style: .warning)
        await sleeper.waitForInvocationCount(1)
        let firstDuration = await sleeper.duration(at: 0)
        XCTAssertEqual(AppSessionViewState.toastVisibleDuration, .seconds(2))
        XCTAssertEqual(firstDuration, AppSessionViewState.toastDuration)

        state.presentToast(text: "second", style: .success)
        await sleeper.waitForInvocationCount(2)
        let replacementCancellationCount = await sleeper.cancellationCount
        XCTAssertEqual(replacementCancellationCount, 1)
        XCTAssertEqual(state.toast?.text, "second")

        await sleeper.finishInvocation(1)
        for _ in 0..<20 where state.toast != nil { await Task.yield() }
        XCTAssertNil(state.toast)
    }

    @MainActor
    func testTerminalExitCancelsPendingToastWork() async throws {
        let center = NotificationCenter()
        let sleeper = ToastSleepProbe()
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let state = AppSessionViewState(
            notificationCenter: center,
            userCore: userCore,
            loadCurrentUser: { throw TestFailure.transient },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        state.presentToast(text: "pending", style: .warning)
        await sleeper.waitForInvocationCount(1)
        let lifecycleGeneration = await userCore.accountLifecycleGeneration()

        center.post(
            name: UserCore.loginRequiredNotification,
            object: nil,
            userInfo: [
                UserCore.loginRequiredNotificationValueKey: true,
                UserCore.sessionChangeReasonNotificationValueKey: UserSessionChangeReason.logout.rawValue,
                UserCore.accountLifecycleGenerationNotificationValueKey:
                    lifecycleGeneration
            ]
        )
        for _ in 0..<20 where state.toast != nil { await Task.yield() }

        XCTAssertNil(state.toast)
        await sleeper.waitForCancellationCount(1)
        let exitCancellationCount = await sleeper.cancellationCount
        XCTAssertEqual(exitCancellationCount, 1)
    }

    private func restoredUserCore() -> UserCore {
        UserCore(credentialStore: InMemoryAccountCredentialStore(token: Token(token: "stored")))
    }

    private func userView(
        id: String,
        username: String = "server-user",
        balance: Int64 = 0
    ) -> UserView {
        UserView(
            id: id,
            username: username,
            email: "user@example.com",
            appleLinked: true,
            hasPassword: false,
            creditBalance: balance,
            inviteCode: "INVITE",
            createdAt: "2026-07-19T00:00:00Z",
            updatedAt: "2026-07-19T00:00:00Z",
            avatar: "https://example.com/avatar.png"
        )
    }
}

private enum TestFailure: Error {
    case transient
}

private actor CurrentUserLoadProbe {
    private var invocations = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var resultContinuation: CheckedContinuation<UserView, Error>?

    var invocationCount: Int { invocations }

    func load() async throws -> UserView {
        invocations += 1
        waiters.forEach { $0.resume() }
        waiters.removeAll()
        return try await withCheckedThrowingContinuation { resultContinuation = $0 }
    }

    func waitForInvocationCount(_ count: Int) async {
        while invocations < count {
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    func succeed(with view: UserView) {
        resultContinuation?.resume(returning: view)
        resultContinuation = nil
    }

    func fail(with error: Error) {
        resultContinuation?.resume(throwing: error)
        resultContinuation = nil
    }
}

private actor SequencedCurrentUserLoadProbe {
    private var results: [Result<UserView, Error>]

    init(_ results: [Result<UserView, Error>]) {
        self.results = results
    }

    func load() async throws -> UserView {
        try results.removeFirst().get()
    }
}

private actor ToastSleepProbe {
    private var durations: [Duration] = []
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var continuations: [Int: CheckedContinuation<Void, Error>] = [:]
    private(set) var cancellationCount = 0

    var invocationCount: Int { durations.count }

    func sleep(for duration: Duration) async throws {
        let index = durations.count
        durations.append(duration)
        waiters.forEach { $0.resume() }
        waiters.removeAll()
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuations[index] = $0 }
            } onCancel: {
                Task { await self.cancel(index) }
            }
        } catch {
            throw error
        }
    }

    func waitForInvocationCount(_ count: Int) async {
        while durations.count < count {
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    func waitForCancellationCount(_ count: Int) async {
        while cancellationCount < count { await Task.yield() }
    }

    func duration(at index: Int) -> Duration { durations[index] }

    func finishInvocation(_ index: Int) {
        continuations.removeValue(forKey: index)?.resume()
    }

    private func cancel(_ index: Int) {
        cancellationCount += 1
        continuations.removeValue(forKey: index)?.resume(throwing: CancellationError())
    }
}

private actor RoutePublicationGate {
    private let blockingInvocation: Int
    private var invocationCount = 0
    private var blockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(blockingInvocation: Int) {
        self.blockingInvocation = blockingInvocation
    }

    func prepare() async {
        invocationCount += 1
        guard invocationCount == blockingInvocation else { return }
        blockedWaiters.forEach { $0.resume() }
        blockedWaiters.removeAll()
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func waitUntilBlocked() async {
        while invocationCount < blockingInvocation || releaseContinuation == nil {
            await withCheckedContinuation { blockedWaiters.append($0) }
        }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

private actor AppSessionNoticeFetchProbe {
    private var invocationCount = 0

    func fetch() -> CreditNoticeView? {
        invocationCount += 1
        return nil
    }

    func waitForInvocationCount(_ expected: Int) async {
        while invocationCount < expected { await Task.yield() }
    }

    func count() -> Int { invocationCount }
}
