import XCTest
@_spi(SessionEpochFencing) import MavioNetwork
@testable import Mavio

final class AccountLifecycleTests: XCTestCase {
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
