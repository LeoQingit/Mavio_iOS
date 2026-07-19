import Foundation
import Observation
import XCTest
@testable import Mavio

@MainActor
final class ClipsTaskFeedbackPresenterTests: XCTestCase {
    func testToastLifecycleDropsArrivalsUntilCooldownEnds() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        defer { presenter.clear() }

        presenter.showToast(.success("Saved to Photos"))
        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.toastVisibility, .appearing)

        try await advance(clock, by: MavioToastMotion.fadeDelay)
        try await waitUntil { presenter.toastVisibility == .visible }
        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")

        try await advance(clock, by: .seconds(2))
        try await waitUntil { presenter.toastVisibility == .disappearing }
        try await advance(clock, by: MavioToastMotion.fadeDelay)
        try await waitUntil { presenter.toast == nil && presenter.isToastCoolingDown }

        presenter.showToast(.failure("Delete Failed"))
        XCTAssertNil(presenter.toast)

        try await advance(clock, by: MavioToastMotion.fadeDelay)
        try await waitUntil { !presenter.isToastCoolingDown }
        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
    }

    func testSuccessArrivingDuringToastCooldownIsDiscardedAtAdmission() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.showToast(.failure("Delete Failed"))
        try await advance(clock, by: MavioToastMotion.fadeDelay)
        try await advance(clock, by: .seconds(2))
        try await advance(clock, by: MavioToastMotion.fadeDelay)
        XCTAssertNil(presenter.toast)
        XCTAssertTrue(presenter.isToastCoolingDown)

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.batchSucceeded(batch))
        await Task.yield()
        try await clock.waitUntilPendingSleepCount(3)
        try await advance(clock, by: .milliseconds(200))
        XCTAssertEqual(presenter.cardVisibility, .visible)
        try await advance(clock, by: .milliseconds(600))
        XCTAssertEqual(presenter.cardVisibility, .disappearing)
        try await advance(clock, by: .milliseconds(200))
        XCTAssertNil(presenter.card)

        XCTAssertNil(presenter.toast)
    }

    func testKeyboardVisibleDiscardsToastArrivals() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        presenter.setKeyboardVisible(true)
        presenter.showToast(.success("Deleted"))
        XCTAssertNil(presenter.toast)
        presenter.clear()
    }

    func testKeyboardVisibleAtSuccessEventDiscardsDelayedSuccessToast() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.setKeyboardVisible(true)
        presenter.consume(.batchSucceeded(batch))
        presenter.setKeyboardVisible(false)

        try await clock.waitUntilPendingSleepCount(1)
        try await advance(clock, by: .milliseconds(200))
        try await advance(clock, by: .milliseconds(600))
        try await waitUntil { presenter.cardVisibility == .disappearing }
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.card == nil }

        XCTAssertNil(presenter.toast)
    }

    func testKeyboardVisibleSuccessJustBeforeMinimumHoldStillFinishesProgressBeforeHiding() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(550))

        presenter.setKeyboardVisible(true)
        presenter.consume(.progress(batch.id, 0.42))
        presenter.consume(.batchSucceeded(batch))
        presenter.setKeyboardVisible(false)
        try await clock.waitUntilPendingSleepCount(2)
        try await advance(clock, by: .milliseconds(50))

        XCTAssertEqual(presenter.card?.progress, 1)
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(49))
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(1))
        try await waitUntil { presenter.cardVisibility == .disappearing }
        XCTAssertNil(presenter.toast)
    }

    func testSuccessKeepsCardFullyVisibleForSixTenthsAfterAppearance() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.batchSucceeded(batch))

        try await clock.waitUntilPendingSleepCount(1)
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(599))
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(1))
        try await waitUntil { presenter.cardVisibility == .disappearing }
        XCTAssertNil(presenter.toast)

        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.card == nil && presenter.toast?.copy == "Saved to Photos" }
        XCTAssertEqual(presenter.toastVisibility, .appearing)
    }

    func testSuccessPublishesOneHundredPercentBeforeCardStartsHiding() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))
        presenter.consume(.progress(batch.id, 0.42))
        presenter.consume(.batchSucceeded(batch))

        XCTAssertEqual(presenter.card?.progress, 1)
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(99))
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(1))
        try await waitUntil { presenter.cardVisibility == .disappearing }
    }

    func testSuccessJustBeforeMinimumHoldStillFinishesProgressBeforeHiding() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(550))

        presenter.consume(.progress(batch.id, 0.42))
        presenter.consume(.batchSucceeded(batch))
        try await clock.waitUntilPendingSleepCount(2)
        try await advance(clock, by: .milliseconds(50))

        XCTAssertEqual(presenter.card?.progress, 1)
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(49))
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(1))
        try await waitUntil { presenter.cardVisibility == .disappearing }
    }

    func testQueuedBatchKeepsCardMountedAndShowsPriorSuccessToast() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))

        try await clock.waitUntilPendingSleepCount(1)
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))
        try await waitUntil { presenter.toast?.copy == "Saved to Photos" }
        XCTAssertEqual(presenter.card?.batch.id, second.id)
        XCTAssertEqual(presenter.card?.phase, .active)
        XCTAssertNotEqual(presenter.cardVisibility, .disappearing)
    }

    func testQueuedBatchAfterMinimumHoldStillShowsPriorSuccessToast() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        try await clock.waitUntilPendingSleepCount(1)
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))
        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))

        try await advance(clock, by: .milliseconds(100))
        try await waitUntil { presenter.toast?.copy == "Saved to Photos" }
        XCTAssertEqual(presenter.card?.batch.id, second.id)
    }

    func testRapidSuccessorSuccessKeepsThePriorOutcomeToast() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))

        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))
        try await advance(clock, by: .milliseconds(50))
        presenter.consume(.batchSucceeded(second))
        await Task.yield()
        try await clock.waitUntilPendingSleepCount(2)

        try await advance(clock, by: .milliseconds(50))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.card?.batch.id, second.id)
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(49))
        XCTAssertEqual(presenter.cardVisibility, .visible)

        try await advance(clock, by: .milliseconds(1))
        XCTAssertEqual(presenter.cardVisibility, .disappearing)
        try await advance(clock, by: .milliseconds(200))
        XCTAssertNil(presenter.card)

        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
    }

    func testReservedPriorSuccessToastWinsOverRapidSuccessorFailure() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))

        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))
        try await clock.waitUntilPendingSleepCount(2)
        try await advance(clock, by: .milliseconds(99))
        presenter.consume(.batchFailed(second, failedIDs: second.clipIDs))

        XCTAssertNil(presenter.toast)
        XCTAssertEqual(presenter.card?.phase, .failed)

        try await advance(clock, by: .milliseconds(1))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
    }

    func testAcceptedSuccessToastWaitsForKeyboardToHide() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))

        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))
        try await clock.waitUntilPendingSleepCount(2)
        try await advance(clock, by: .milliseconds(99))
        presenter.setKeyboardVisible(true)

        try await advance(clock, by: .milliseconds(1))
        XCTAssertNil(presenter.toast)

        presenter.setKeyboardVisible(false)
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
    }

    func testFailedSubBatchUsesOriginalIdentityAndBecomesRetryBatch() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let original = Self.batch(operation: .download)
        let item = Self.item(title: "Clip 01")
        let failed = ClipTaskBatch(
            operation: .download,
            clipIDs: [item.clipID],
            originalBatchID: original.originalBatchID,
            originalDeduplicationKey: original.deduplicationKey
        )
        defer { presenter.clear() }

        presenter.consume(.batchStarted(original, item))
        presenter.consume(.batchFailed(failed, failedIDs: failed.clipIDs))

        XCTAssertEqual(presenter.card?.id, failed.id)
        XCTAssertEqual(presenter.card?.batch, failed)
        XCTAssertEqual(presenter.card?.phase, .failed)
        XCTAssertEqual(presenter.toast?.copy, "Download Failed")
    }

    func testFailureRetainsInterruptedProgress() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.progress(batch.id, 0.42))
        presenter.consume(.batchFailed(batch, failedIDs: batch.clipIDs))

        XCTAssertEqual(presenter.card?.phase, .failed)
        XCTAssertEqual(presenter.card?.progress, 0.42)
    }

    func testFailedSubBatchDisplaysItsFirstFailedItemInsteadOfLastProcessedItem() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let first = Self.item(title: "Clip 01")
        let second = Self.item(title: "Clip 02")
        let third = Self.item(title: "Clip 03")
        let original = ClipTaskBatch(
            operation: .download,
            clipIDs: [first.clipID, second.clipID, third.clipID]
        )
        let failed = ClipTaskBatch(
            operation: .download,
            clipIDs: [first.clipID],
            originalBatchID: original.originalBatchID,
            originalDeduplicationKey: original.deduplicationKey
        )
        defer { presenter.clear() }

        presenter.consume(.batchStarted(original, first))
        presenter.consume(.itemChanged(original, second, 1.0 / 3.0))
        presenter.consume(.itemChanged(original, third, 2.0 / 3.0))
        presenter.consume(.batchFailed(failed, failedIDs: failed.clipIDs))

        XCTAssertEqual(presenter.card?.item, first)
        XCTAssertEqual(presenter.card?.batch, failed)
    }

    func testIdleSilentlyRemovesAbandonedFailedCard() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.batchFailed(batch, failedIDs: batch.clipIDs))
        presenter.consume(.idle)

        try await clock.waitUntilPendingSleepCount(2)
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.cardVisibility == .visible }
        try await advance(clock, by: .milliseconds(600))
        try await waitUntil { presenter.cardVisibility == .disappearing }
        try await advance(clock, by: .milliseconds(200))
        try await waitUntil { presenter.card == nil }
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
    }

    func testIdleDoesNotRemoveActiveSuccessor() {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let failed = Self.batch(operation: .delete)
        let successor = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(failed, Self.item(title: "Clip 01")))
        presenter.consume(.batchFailed(failed, failedIDs: failed.clipIDs))
        presenter.consume(.batchStarted(successor, Self.item(title: "Clip 02")))
        presenter.consume(.idle)

        XCTAssertEqual(presenter.card?.batch.id, successor.id)
        XCTAssertEqual(presenter.card?.phase, .active)
    }

    func testItemChangeUpdatesClipAndOverallProgress() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let batch = ClipTaskBatch(operation: .download, clipIDs: [UUID(), UUID()])
        let first = Self.item(title: "Clip 01")
        let second = Self.item(title: "Clip 02")
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, first))
        presenter.consume(.itemChanged(batch, second, 0.5))
        XCTAssertEqual(presenter.card?.item, second)
        XCTAssertEqual(presenter.card?.progress, 0.5)
    }

    func testProgressEventsNeverMoveActiveCardBackward() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let batch = ClipTaskBatch(operation: .download, clipIDs: [UUID(), UUID()])
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.progress(batch.id, 0.34))
        presenter.consume(.progress(batch.id, 0.25))

        XCTAssertEqual(presenter.card?.progress, 0.34)
    }

    func testItemChangeNeverMovesOverallProgressBackward() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let batch = ClipTaskBatch(operation: .download, clipIDs: [UUID(), UUID()])
        let second = Self.item(title: "Clip 02")
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.progress(batch.id, 0.34))
        presenter.consume(.itemChanged(batch, second, 0.25))

        XCTAssertEqual(presenter.card?.item, second)
        XCTAssertEqual(presenter.card?.progress, 0.34)
    }

    func testStitchCardCarriesFirstThumbnailCountAndAggregateDuration() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        let thumbnail = URL(fileURLWithPath: "/tmp/first-thumbnail.jpg")
        let first = Self.item(duration: 12, thumbnailURL: thumbnail)
        let batch = ClipTaskBatch(
            operation: .stitch,
            clipIDs: [first.clipID, UUID(), UUID()],
            aggregateDuration: 42
        )
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, first))
        XCTAssertEqual(presenter.card?.item.thumbnailURL, thumbnail)
        XCTAssertEqual(presenter.card?.selectedClipCount, 3)
        XCTAssertEqual(presenter.card?.aggregateDuration, 42)
        XCTAssertEqual(presenter.card?.title, "Creating video")
    }

    func testObscuredContentDoesNotPauseToastClock() async throws {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        defer { presenter.clear() }

        presenter.showToast(.success("Deleted"))
        presenter.setContentObscured(true)
        try await advance(clock, by: .milliseconds(200))
        try await advance(clock, by: .seconds(2))
        try await waitUntil { presenter.toastVisibility == .disappearing }
        XCTAssertTrue(presenter.isContentObscured)
    }

    func testClearGenerationFencesExplicitStaleTimerCompletion() async throws {
        let clock = ManualFeedbackClock(ignoresCancellation: true)
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)

        presenter.showToast(.success("Deleted"))
        try await clock.waitUntilPendingSleepCount(1)
        presenter.clear()
        presenter.showToast(.failure("Delete Failed"))
        try await clock.waitUntilPendingSleepCount(2)

        try await clock.completeOldestIgnoringCancellation()
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
        XCTAssertEqual(presenter.toastVisibility, .appearing)
        presenter.clear()
        try await clock.completeAllIgnoringCancellation()
    }

    private static func batch(operation: ClipTaskOperation) -> ClipTaskBatch {
        .init(operation: operation, clipIDs: [UUID()])
    }

    private static func item(
        title: String = "Clip 01",
        duration: TimeInterval = 12,
        thumbnailURL: URL? = nil
    ) -> ClipTaskItem {
        .init(
            clipID: UUID(),
            displayOrder: 0,
            title: title,
            duration: duration,
            thumbnailURL: thumbnailURL
        )
    }

    private func advance(_ clock: ManualFeedbackClock, by duration: Duration) async throws {
        try await clock.waitUntilPendingSleepCount(1)
        try await clock.advance(by: duration)
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async throws {
        guard !condition() else { return }
        let waiter = PresenterConditionWaiter(condition: condition)
        try await waiter.wait()
    }
}

@MainActor
private final class PresenterConditionWaiter {
    private let condition: @MainActor () -> Bool
    private var continuation: CheckedContinuation<Void, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var isCancelled = false

    init(condition: @escaping @MainActor () -> Bool) {
        self.condition = condition
    }

    func wait() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                self.continuation = continuation
                timeoutTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    self?.finish(throwing: FeedbackTestWaitError.timedOut)
                }
                start()
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancel()
            }
        }
    }

    private func start() {
        guard !isCancelled else {
            finish(throwing: CancellationError())
            return
        }
        guard !condition() else {
            finish()
            return
        }

        withObservationTracking {
            _ = condition()
        } onChange: { [weak self] in
            Task { @MainActor in self?.start() }
        }
    }

    private func cancel() {
        isCancelled = true
        finish(throwing: CancellationError())
    }

    private func finish(throwing error: Error? = nil) {
        guard let continuation else { return }
        self.continuation = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume(returning: ())
        }
    }
}

private enum FeedbackTestWaitError: Error {
    case timedOut
}

private actor ManualFeedbackClock: ClipsFeedbackClock {
    private struct Sleep {
        let id: UUID
        let deadline: Duration
        let continuation: CheckedContinuation<Void, Error>
    }

    private struct CountWaiter {
        let id: UUID
        let target: Int
        let continuation: CheckedContinuation<Void, Error>
    }

    private let ignoresCancellation: Bool
    private var now: Duration = .zero
    private var sleeps: [Sleep] = []
    private var returnedSleepCount = 0
    private var cancelledSleepIDs: Set<UUID> = []
    private var pendingSleepWaiters: [CountWaiter] = []
    private var returnedSleepWaiters: [CountWaiter] = []
    private var pendingTimeoutTasks: [UUID: Task<Void, Never>] = [:]
    private var returnedTimeoutTasks: [UUID: Task<Void, Never>] = [:]

    init(ignoresCancellation: Bool = false) {
        self.ignoresCancellation = ignoresCancellation
    }

    func sleep(for duration: Duration) async throws {
        let id = UUID()
        defer {
            returnedSleepCount += 1
            resumeReturnedSleepWaiters()
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                guard cancelledSleepIDs.remove(id) == nil else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                sleeps.append(.init(id: id, deadline: now + duration, continuation: continuation))
                resumePendingSleepWaiters()
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    func waitUntilPendingSleepCount(_ count: Int) async throws {
        guard sleeps.count < count else { return }
        let id = UUID()
        try await withCheckedThrowingContinuation { continuation in
            pendingSleepWaiters.append(.init(id: id, target: count, continuation: continuation))
            pendingTimeoutTasks[id] = timeoutTask { [weak self] in
                await self?.timeoutPendingSleepWaiter(id)
            }
        }
    }

    func advance(by duration: Duration) async throws {
        now += duration
        let due = sleeps.filter { $0.deadline <= now }
        sleeps.removeAll { $0.deadline <= now }
        let expectedReturns = returnedSleepCount + due.count
        due.forEach { $0.continuation.resume() }
        try await waitUntilReturnedSleepCount(expectedReturns)
        await MainActor.run {}
    }

    func completeOldestIgnoringCancellation() async throws {
        guard !sleeps.isEmpty else { return }
        let expectedReturns = returnedSleepCount + 1
        sleeps.removeFirst().continuation.resume()
        try await waitUntilReturnedSleepCount(expectedReturns)
        await MainActor.run {}
    }

    func completeAllIgnoringCancellation() async throws {
        let pending = sleeps
        sleeps.removeAll()
        let expectedReturns = returnedSleepCount + pending.count
        pending.forEach { $0.continuation.resume() }
        try await waitUntilReturnedSleepCount(expectedReturns)
        await MainActor.run {}
    }

    private func cancel(_ id: UUID) {
        guard !ignoresCancellation else { return }
        guard let index = sleeps.firstIndex(where: { $0.id == id }) else {
            cancelledSleepIDs.insert(id)
            return
        }
        sleeps.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    private func waitUntilReturnedSleepCount(_ count: Int) async throws {
        guard returnedSleepCount < count else { return }
        let id = UUID()
        try await withCheckedThrowingContinuation { continuation in
            returnedSleepWaiters.append(.init(id: id, target: count, continuation: continuation))
            returnedTimeoutTasks[id] = timeoutTask { [weak self] in
                await self?.timeoutReturnedSleepWaiter(id)
            }
        }
    }

    private func resumePendingSleepWaiters() {
        let ready = pendingSleepWaiters.filter { sleeps.count >= $0.target }
        pendingSleepWaiters.removeAll { sleeps.count >= $0.target }
        ready.forEach { waiter in
            pendingTimeoutTasks.removeValue(forKey: waiter.id)?.cancel()
            waiter.continuation.resume(returning: ())
        }
    }

    private func resumeReturnedSleepWaiters() {
        let ready = returnedSleepWaiters.filter { returnedSleepCount >= $0.target }
        returnedSleepWaiters.removeAll { returnedSleepCount >= $0.target }
        ready.forEach { waiter in
            returnedTimeoutTasks.removeValue(forKey: waiter.id)?.cancel()
            waiter.continuation.resume(returning: ())
        }
    }

    private func timeoutPendingSleepWaiter(_ id: UUID) {
        guard let index = pendingSleepWaiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = pendingSleepWaiters.remove(at: index)
        pendingTimeoutTasks[id] = nil
        waiter.continuation.resume(throwing: FeedbackTestWaitError.timedOut)
    }

    private func timeoutReturnedSleepWaiter(_ id: UUID) {
        guard let index = returnedSleepWaiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = returnedSleepWaiters.remove(at: index)
        returnedTimeoutTasks[id] = nil
        waiter.continuation.resume(throwing: FeedbackTestWaitError.timedOut)
    }

    private func timeoutTask(
        _ action: @escaping @Sendable () async -> Void
    ) -> Task<Void, Never> {
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await action()
        }
    }
}
