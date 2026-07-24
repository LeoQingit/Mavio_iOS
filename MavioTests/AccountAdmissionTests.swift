import MavioNetwork
import XCTest
@testable import Mavio

final class AccountAdmissionTests: XCTestCase {
    func testMainTabActionContextRequiresSameGenerationTabAndRoute() {
        let sessionID = UUID()
        let context = MainTabAccountActionContext(
            generation: 4,
            tab: .home,
            homePath: [.analysis(sessionID)],
            profilePath: nil
        )

        XCTAssertTrue(context.isCurrent(
            generation: 4,
            selectedTab: .home,
            homePath: [.analysis(sessionID)],
            profilePath: []
        ))
        XCTAssertFalse(context.isCurrent(
            generation: 5,
            selectedTab: .home,
            homePath: [.analysis(sessionID)],
            profilePath: []
        ))
        XCTAssertFalse(context.isCurrent(
            generation: 4,
            selectedTab: .profile,
            homePath: [.analysis(sessionID)],
            profilePath: []
        ))
        XCTAssertFalse(context.isCurrent(
            generation: 4,
            selectedTab: .home,
            homePath: [],
            profilePath: []
        ))
    }

    func testMainTabActionContextRejectsRoundTripBackToSameRouteAfterRevisionChanges() {
        let sessionID = UUID()
        let route = [HomeRoute.analysis(sessionID)]
        let captured = MainTabAccountActionContext(
            generation: 10,
            tab: .home,
            homePath: route,
            profilePath: nil
        )

        XCTAssertFalse(captured.isCurrent(
            generation: 12,
            selectedTab: .home,
            homePath: route,
            profilePath: []
        ))
    }

    @MainActor
    func testExistingIdentityActorHopRechecksCurrentActionBeforeReturning() async {
        let probe = AdmissionUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        await probe.succeed(with: userView())
        await state.waitForCurrentUserRefreshForTesting()
        var checks = 0

        let identity = await state.admitAccountAction {
            checks += 1
            return checks == 1
        }

        XCTAssertNil(identity)
        XCTAssertGreaterThanOrEqual(checks, 2)
    }

    @MainActor
    func testRefreshedIdentityActorHopRechecksCurrentActionBeforeReturning() async {
        let probe = AdmissionUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        var checks = 0
        let action = Task {
            await state.admitAccountAction {
                checks += 1
                return checks < 3
            }
        }
        await probe.succeed(with: userView())

        let identity = await action.value
        XCTAssertNil(identity)
        XCTAssertGreaterThanOrEqual(checks, 3)
    }

    @MainActor
    func testConcurrentBlockedActionsJoinOneProfileFlightAndResumeValidActionsOnce() async {
        let probe = AdmissionUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        var valid = true
        async let upload = state.admitAccountAction(isCurrent: { valid })
        async let record = state.admitAccountAction(isCurrent: { true })
        async let localContent = state.admitAccountAction(isCurrent: { true })
        await Task.yield()
        let invocationCountBeforeSuccess = await probe.invocationCount
        XCTAssertEqual(invocationCountBeforeSuccess, 1)

        await probe.succeed(with: userView())
        let admitted = await (upload, record, localContent)

        XCTAssertEqual(admitted.0?.userID, "real-user")
        XCTAssertEqual(admitted.1?.userID, "real-user")
        XCTAssertEqual(admitted.2?.userID, "real-user")
        let invocationCountAfterSuccess = await probe.invocationCount
        XCTAssertEqual(invocationCountAfterSuccess, 1)
        valid = false
    }

    @MainActor
    func testNavigationChangeAndCancellationSuppressContinuation() async {
        let probe = AdmissionUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        var routeIsCurrent = true
        let navigated = Task {
            await state.admitAccountAction(isCurrent: { routeIsCurrent })
        }
        let cancelled = Task {
            await state.admitAccountAction(isCurrent: { true })
        }
        routeIsCurrent = false
        cancelled.cancel()
        await probe.succeed(with: userView())

        let navigatedIdentity = await navigated.value
        let cancelledIdentity = await cancelled.value
        XCTAssertNil(navigatedIdentity)
        XCTAssertNil(cancelledIdentity)
    }

    @MainActor
    func testAdmissionOwnedTransientFlightShowsExactLoadingToastOnce() async {
        let probe = AdmissionUserLoadProbe()
        let sleeper = AdmissionToastSleepProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        await probe.fail(with: AdmissionFailure.transient)
        await state.waitForCurrentUserRefreshForTesting()
        await sleeper.waitForInvocationCount(1)
        let baselineToastCount = await sleeper.invocationCount

        let action = Task {
            await state.admitAccountAction(isCurrent: { true })
        }
        await probe.waitForInvocationCount(2)
        let profile = Task {
            await state.refreshCurrentUser(feedback: .profile)
        }
        await probe.fail(with: AdmissionFailure.transient)
        _ = await (action.value, profile.value)
        await sleeper.waitForInvocationCount(baselineToastCount + 1)

        XCTAssertEqual(state.toast?.text, "Still loading your account. Please try again.")
        let toastCount = await sleeper.invocationCount
        XCTAssertEqual(toastCount, baselineToastCount + 1)
    }

    @MainActor
    func testProfileOwnedTransientFlightUpgradesToAdmissionFeedbackWhenAdmissionJoins() async {
        let probe = AdmissionUserLoadProbe()
        let sleeper = AdmissionToastSleepProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        await probe.fail(with: AdmissionFailure.transient)
        await state.waitForCurrentUserRefreshForTesting()
        await sleeper.waitForInvocationCount(1)
        let baselineToastCount = await sleeper.invocationCount

        let profile = Task {
            await state.refreshCurrentUser(feedback: .profile)
        }
        await probe.waitForInvocationCount(2)
        let action = Task {
            await state.admitAccountAction(isCurrent: { true })
        }
        await probe.fail(with: AdmissionFailure.transient)
        _ = await (profile.value, action.value)
        await sleeper.waitForInvocationCount(baselineToastCount + 1)

        XCTAssertEqual(state.toast?.text, "Still loading your account. Please try again.")
        let toastCount = await sleeper.invocationCount
        XCTAssertEqual(toastCount, baselineToastCount + 1)
    }

    @MainActor
    func testTerminalInvalidationUsesOnlySessionExpiredRouteAndToast() async throws {
        let userCore = restoredUserCore()
        let probe = AdmissionUserLoadProbe()
        let sleeper = AdmissionToastSleepProbe()
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { try await probe.load() },
            sleep: { try await sleeper.sleep(for: $0) }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)

        let action = Task {
            await state.admitAccountAction(isCurrent: { true })
        }
        let generation = await userCore.sessionGeneration()
        _ = try await userCore
            .clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(generation)
        await probe.fail(with: AdmissionFailure.transient)

        let admittedIdentity = await action.value
        XCTAssertNil(admittedIdentity)
        XCTAssertEqual(state.displayState, .loginRequired)
        XCTAssertEqual(state.toast?.text, "Your session has expired. Please log in again.")
        let toastCount = await sleeper.invocationCount
        XCTAssertEqual(toastCount, 1)
    }

    @MainActor
    func testPlaceholderCannotRunOwnedStoreOperation() async {
        let probe = AdmissionUserLoadProbe()
        let state = AppSessionViewState(
            userCore: restoredUserCore(),
            loadCurrentUser: { try await probe.load() }
        )
        await state.waitForBootstrapForTesting()
        await probe.waitForInvocationCount(1)
        var storeOperations = 0

        let action = Task {
            if await state.admitAccountAction(isCurrent: { true }) != nil {
                storeOperations += 1
            }
        }
        await probe.fail(with: AdmissionFailure.transient)
        await action.value

        XCTAssertEqual(storeOperations, 0)
    }

    private func restoredUserCore() -> UserCore {
        UserCore(credentialStore: InMemoryAccountCredentialStore(token: Token(token: "stored")))
    }

    private func userView() -> UserView {
        UserView(
            id: "real-user",
            username: "alice",
            email: "alice@example.com",
            appleLinked: false,
            hasPassword: true,
            creditBalance: 4,
            inviteCode: "INVITE",
            createdAt: "2026-07-19T00:00:00Z",
            updatedAt: "2026-07-19T00:00:00Z",
            avatar: nil
        )
    }
}

private enum AdmissionFailure: Error { case transient }

private actor AdmissionUserLoadProbe {
    private var invocations = 0
    private var resultContinuation: CheckedContinuation<UserView, Error>?

    var invocationCount: Int { invocations }

    func load() async throws -> UserView {
        invocations += 1
        return try await withCheckedThrowingContinuation { resultContinuation = $0 }
    }

    func waitForInvocationCount(_ count: Int) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while invocations < count {
            guard clock.now < deadline else {
                XCTFail("Timed out waiting for \(count) current-user request(s)")
                return
            }
            await Task.yield()
        }
    }

    func succeed(with user: UserView) {
        resultContinuation?.resume(returning: user)
        resultContinuation = nil
    }

    func fail(with error: Error) {
        resultContinuation?.resume(throwing: error)
        resultContinuation = nil
    }
}

private actor AdmissionToastSleepProbe {
    private(set) var invocationCount = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var continuations: [Int: CheckedContinuation<Void, Error>] = [:]

    func sleep(for duration: Duration) async throws {
        let index = invocationCount
        invocationCount += 1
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
        while invocationCount < count {
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    private func cancel(_ index: Int) {
        continuations.removeValue(forKey: index)?.resume(throwing: CancellationError())
    }
}
