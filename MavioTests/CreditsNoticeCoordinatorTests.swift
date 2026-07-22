import XCTest
import MavioNetwork
@testable import Mavio

final class CreditsNoticeCoordinatorTests: XCTestCase {
    @MainActor
    func testRealIdentityWhileActiveFetchesImmediatelyAndSleepsFromCompletion() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let identity = UserSessionIdentity(userID: "player-1", generation: 7)
        let coordinator = CreditsNoticeCoordinator(
            fetchNotice: { try await fetch.fetch() },
            markRead: { _ in },
            refreshCurrentUser: {},
            now: { clock.now },
            sleepUntil: { try await clock.sleep(until: $0) }
        )

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(identity)
        await fetch.waitForInvocationCount(1)
        XCTAssertEqual(clock.pendingDeadlines, [])

        await fetch.succeed(with: nil)
        await clock.waitForSleeperCount(1)

        XCTAssertEqual(clock.pendingDeadlines, [.seconds(60)])
    }

    @MainActor
    func testActiveTimerFetchesOnRepeatedSixtySecondTicks() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: nil)
        await clock.waitForSleeperCount(1)

        clock.advance(to: .seconds(60))
        await fetch.waitForInvocationCount(2)
        await fetch.succeed(with: nil)
        await clock.waitForSleeperCount(1)
        XCTAssertEqual(clock.pendingDeadlines, [.seconds(120)])

        clock.advance(to: .seconds(120))
        await fetch.waitForInvocationCount(3)
    }

    @MainActor
    func testRepeatedActiveIsNoOpAndDoesNotResetCurrentDeadline() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: nil)
        await clock.waitForSleeperCount(1)
        XCTAssertEqual(clock.pendingDeadlines, [.seconds(60)])

        clock.advance(to: .seconds(15))
        coordinator.setSceneActivity(.active)
        for _ in 0..<40 { await Task.yield() }

        let count = await fetch.count()
        XCTAssertEqual(count, 1)
        XCTAssertEqual(clock.pendingDeadlines, [.seconds(60)])
    }

    @MainActor
    func testTimerRequiresIdentityPausesOffActiveAndResumeFetchesImmediately() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)

        coordinator.setSceneActivity(.active)
        for _ in 0..<20 { await Task.yield() }
        let beforeIdentityCount = await fetch.invocationCount
        XCTAssertEqual(beforeIdentityCount, 0)
        XCTAssertTrue(clock.pendingDeadlines.isEmpty)

        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: nil)
        await clock.waitForSleeperCount(1)

        coordinator.setSceneActivity(.background)
        await clock.waitForSleeperCount(0)
        clock.advance(to: .seconds(90))
        for _ in 0..<20 { await Task.yield() }
        let backgroundCount = await fetch.invocationCount
        XCTAssertEqual(backgroundCount, 1)

        coordinator.setSceneActivity(.active)
        await fetch.waitForInvocationCount(2)
    }

    @MainActor
    func testFetchedNoticePresentsOncePerIdentitySession() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)
        let notice = CreditNoticeView(id: "notice-1", detail: "Ten credits arrived")

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: notice)
        await coordinator.waitForFetchForTesting()

        XCTAssertEqual(coordinator.banner, notice)
        coordinator.dismissBanner(id: notice.id)
        XCTAssertNil(coordinator.banner)

        await clock.waitForSleeperCount(1)
        clock.advance(to: .seconds(60))
        await fetch.waitForInvocationCount(2)
        await fetch.succeed(with: notice)
        await coordinator.waitForFetchForTesting()

        XCTAssertNil(coordinator.banner)
    }

    @MainActor
    func testBlockersFormASetAndPendingNoticeIsIdentityBound() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)
        let firstIdentity = UserSessionIdentity(userID: "player-1", generation: 1)

        coordinator.setBlocker(.recording, isBlocked: true)
        coordinator.setBlocker(.clipsPlayback, isBlocked: true)
        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(firstIdentity)
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: CreditNoticeView(id: "blocked", detail: "Blocked"))
        await coordinator.waitForFetchForTesting()

        XCTAssertNil(coordinator.banner)
        coordinator.setBlocker(.recording, isBlocked: false)
        XCTAssertNil(coordinator.banner)

        coordinator.setBlocker(.clipsPlayback, isBlocked: false)
        XCTAssertEqual(coordinator.banner?.id, "blocked")
        coordinator.dismissBanner(id: "blocked")

        coordinator.setBlocker(.clipsPlayback, isBlocked: true)
        await clock.waitForSleeperCount(1)
        clock.advance(to: .seconds(60))
        await fetch.waitForInvocationCount(2)
        await fetch.succeed(with: CreditNoticeView(id: "discard", detail: "Discard"))
        await coordinator.waitForFetchForTesting()
        XCTAssertNil(coordinator.banner)

        coordinator.setIdentity(UserSessionIdentity(userID: "player-2", generation: 2))
        coordinator.setBlocker(.clipsPlayback, isBlocked: false)
        XCTAssertNil(coordinator.banner, "account change must discard the pending notice")
    }

    @MainActor
    func testAccountDeletionConfirmationBlockerDefersNoticeUntilDismissed() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)
        let identity = UserSessionIdentity(userID: "player", generation: 1)

        coordinator.setBlocker(.accountDeletionConfirmation, isBlocked: true)
        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(identity)
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: CreditNoticeView(id: "deferred", detail: "Deferred"))
        await coordinator.waitForFetchForTesting()

        XCTAssertNil(coordinator.banner)
        coordinator.setBlocker(.accountDeletionConfirmation, isBlocked: false)
        XCTAssertEqual(coordinator.banner?.id, "deferred")
    }

    @MainActor
    func testSessionDeletionConfirmationBlockerDefersNoticeUntilDismissed() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)
        let identity = UserSessionIdentity(userID: "player", generation: 1)

        coordinator.setBlocker(.sessionDeletionConfirmation, isBlocked: true)
        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(identity)
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: CreditNoticeView(id: "session-deferred", detail: "Deferred"))
        await coordinator.waitForFetchForTesting()

        XCTAssertNil(coordinator.banner)
        coordinator.setBlocker(.sessionDeletionConfirmation, isBlocked: false)
        XCTAssertEqual(coordinator.banner?.id, "session-deferred")
    }

    @MainActor
    func testMarkReadAndRefreshStartOnlyAfterBannerIsFullyVisible() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let markRead = CreditsNoticeMarkReadProbe()
        let refresh = CreditsNoticeRefreshProbe()
        let coordinator = makeCoordinator(
            clock: clock,
            fetch: fetch,
            markRead: { try await markRead.mark($0) },
            refreshCurrentUser: { await refresh.refresh() }
        )

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: CreditNoticeView(id: "notice", detail: "Credits"))
        await coordinator.waitForFetchForTesting()

        let markCountBeforeEntrance = await markRead.count()
        let refreshCountBeforeEntrance = await refresh.count()
        XCTAssertEqual(markCountBeforeEntrance, 0)
        XCTAssertEqual(refreshCountBeforeEntrance, 0)

        coordinator.bannerDidBecomeFullyVisible(id: "notice")
        await markRead.waitForInvocationCount(1)
        await refresh.waitForInvocationCount(1)
        let markedIDs = await markRead.ids()
        XCTAssertEqual(markedIDs, ["notice"])

        coordinator.bannerDidBecomeFullyVisible(id: "notice")
        for _ in 0..<20 { await Task.yield() }
        let finalMarkCount = await markRead.count()
        let finalRefreshCount = await refresh.count()
        XCTAssertEqual(finalMarkCount, 1)
        XCTAssertEqual(finalRefreshCount, 1)
    }

    @MainActor
    func testFailedMarkReadRetriesOnceOnNextActivationWithoutRepresentingNotice() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let markRead = CreditsNoticeMarkReadProbe(failureCount: 1)
        let coordinator = makeCoordinator(
            clock: clock,
            fetch: fetch,
            markRead: { try await markRead.mark($0) }
        )
        let notice = CreditNoticeView(id: "notice", detail: "Credits")

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: notice)
        await coordinator.waitForFetchForTesting()
        coordinator.bannerDidBecomeFullyVisible(id: notice.id)
        await markRead.waitForInvocationCount(1)
        for _ in 0..<20 { await Task.yield() }
        coordinator.dismissBanner(id: notice.id)

        coordinator.setSceneActivity(.inactive)
        coordinator.setSceneActivity(.active)
        await markRead.waitForInvocationCount(2)
        await fetch.waitForInvocationCount(2)
        await fetch.succeed(with: notice)
        await coordinator.waitForFetchForTesting()

        XCTAssertNil(coordinator.banner)
        let ids = await markRead.ids()
        XCTAssertEqual(ids, ["notice", "notice"])
    }

    @MainActor
    func testStableIdentityJoinsWorkAndAccountChangeDiscardsLateFetch() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)
        let identity = UserSessionIdentity(userID: "player", generation: 1)

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(identity)
        await fetch.waitForInvocationCount(1)
        coordinator.setIdentity(identity) // token refresh keeps this stable identity
        coordinator.setSceneActivity(.active)
        for _ in 0..<20 { await Task.yield() }
        let overlappingCount = await fetch.count()
        XCTAssertEqual(overlappingCount, 1)

        await fetch.succeed(with: CreditNoticeView(id: "current", detail: "Current"))
        await coordinator.waitForFetchForTesting()
        XCTAssertEqual(coordinator.banner?.id, "current")
        coordinator.dismissBanner(id: "current")

        await clock.waitForSleeperCount(1)
        clock.advance(to: .seconds(60))
        await fetch.waitForInvocationCount(2)
        coordinator.setIdentity(UserSessionIdentity(userID: "new", generation: 2))
        await fetch.waitForInvocationCount(3)
        await fetch.succeed(with: CreditNoticeView(id: "stale", detail: "Stale"))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertNil(coordinator.banner)
        await fetch.succeed(with: nil)
    }

    @MainActor
    func testFetchFailureIsSilentAndWaitsForNextNormalTick() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(UserSessionIdentity(userID: "player", generation: 1))
        await fetch.waitForInvocationCount(1)
        await fetch.fail()
        await clock.waitForSleeperCount(1)
        for _ in 0..<20 { await Task.yield() }
        let preTickCount = await fetch.count()
        XCTAssertEqual(preTickCount, 1)
        XCTAssertNil(coordinator.banner)

        clock.advance(to: .seconds(60))
        await fetch.waitForInvocationCount(2)
    }

    @MainActor
    func testGenerationBoundDeletionSuspensionPausesPollingWithoutClearingNoticeMemory() async {
        let clock = CreditsNoticeManualClock()
        let fetch = CreditsNoticeFetchProbe()
        let coordinator = makeCoordinator(clock: clock, fetch: fetch)
        let identity = UserSessionIdentity(userID: "player", generation: 4)
        let notice = CreditNoticeView(id: "notice", detail: "Credits arrived")

        coordinator.setSceneActivity(.active)
        coordinator.setIdentity(identity)
        await fetch.waitForInvocationCount(1)
        await fetch.succeed(with: notice)
        await coordinator.waitForFetchForTesting()
        coordinator.dismissBanner(id: notice.id)
        await clock.waitForSleeperCount(1)

        coordinator.setPollingSuspended(true, for: identity)
        await clock.waitForSleeperCount(0)
        coordinator.setSceneActivity(.active)
        clock.advance(to: .seconds(90))
        for _ in 0..<30 { await Task.yield() }
        let suspendedCount = await fetch.invocationCount
        XCTAssertEqual(suspendedCount, 1)
        XCTAssertNil(coordinator.banner)

        coordinator.setPollingSuspended(false, for: identity)
        await fetch.waitForInvocationCount(2)
        await fetch.succeed(with: notice)
        await coordinator.waitForFetchForTesting()
        XCTAssertNil(coordinator.banner, "seen IDs survive a deletion attempt")
    }

    @MainActor
    private func makeCoordinator(
        clock: CreditsNoticeManualClock,
        fetch: CreditsNoticeFetchProbe,
        markRead: @escaping CreditsNoticeCoordinator.MarkRead = { _ in },
        refreshCurrentUser: @escaping CreditsNoticeCoordinator.RefreshCurrentUser = {}
    ) -> CreditsNoticeCoordinator {
        CreditsNoticeCoordinator(
            fetchNotice: { try await fetch.fetch() },
            markRead: markRead,
            refreshCurrentUser: refreshCurrentUser,
            now: { clock.now },
            sleepUntil: { try await clock.sleep(until: $0) }
        )
    }
}

private actor CreditsNoticeFetchProbe {
    private var continuations: [CheckedContinuation<CreditNoticeView?, Error>] = []
    private(set) var invocationCount = 0

    func fetch() async throws -> CreditNoticeView? {
        invocationCount += 1
        return try await withCheckedThrowingContinuation { continuations.append($0) }
    }

    func waitForInvocationCount(_ expected: Int) async {
        while invocationCount < expected { await Task.yield() }
    }

    func count() -> Int { invocationCount }

    func succeed(with notice: CreditNoticeView?) {
        continuations.removeFirst().resume(returning: notice)
    }

    func fail() {
        continuations.removeFirst().resume(throwing: CreditsNoticeTestFailure.expected)
    }
}

private actor CreditsNoticeMarkReadProbe {
    private var recordedIDs: [String] = []
    private var remainingFailures: Int

    init(failureCount: Int = 0) {
        remainingFailures = failureCount
    }

    func mark(_ id: String) async throws {
        recordedIDs.append(id)
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw CreditsNoticeTestFailure.expected
        }
    }

    func waitForInvocationCount(_ expected: Int) async {
        while recordedIDs.count < expected { await Task.yield() }
    }

    func count() -> Int { recordedIDs.count }
    func ids() -> [String] { recordedIDs }
}

private enum CreditsNoticeTestFailure: Error {
    case expected
}

private actor CreditsNoticeRefreshProbe {
    private var invocationCount = 0

    func refresh() { invocationCount += 1 }

    func waitForInvocationCount(_ expected: Int) async {
        while invocationCount < expected { await Task.yield() }
    }

    func count() -> Int { invocationCount }
}

private final class CreditsNoticeManualClock: @unchecked Sendable {
    private struct Sleeper {
        let id: UUID
        let deadline: Duration
        let continuation: CheckedContinuation<Void, Error>
    }

    private let lock = NSLock()
    private var current = Duration.zero
    private var sleepers: [Sleeper] = []

    var now: Duration { lock.withLock { current } }
    var pendingDeadlines: [Duration] { lock.withLock { sleepers.map(\.deadline) } }

    func sleep(until deadline: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock {
                    sleepers.append(Sleeper(
                        id: id,
                        deadline: deadline,
                        continuation: continuation
                    ))
                }
            }
        } onCancel: {
            let continuation = lock.withLock { () -> CheckedContinuation<Void, Error>? in
                guard let index = sleepers.firstIndex(where: { $0.id == id }) else { return nil }
                return sleepers.remove(at: index).continuation
            }
            continuation?.resume(throwing: CancellationError())
        }
    }

    func waitForSleeperCount(_ expected: Int) async {
        while pendingDeadlines.count != expected { await Task.yield() }
    }

    func advance(to instant: Duration) {
        let ready = lock.withLock { () -> [CheckedContinuation<Void, Error>] in
            current = instant
            let ready = sleepers.filter { $0.deadline <= instant }.map(\.continuation)
            sleepers.removeAll { $0.deadline <= instant }
            return ready
        }
        ready.forEach { $0.resume() }
    }
}
