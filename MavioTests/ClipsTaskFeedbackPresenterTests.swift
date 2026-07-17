import Foundation
import Observation
import XCTest
@testable import Mavio

@MainActor
final class ClipsTaskFeedbackPresenterTests: XCTestCase {
    func testToastLifecycleDropsArrivalsUntilCooldownEnds() async {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        defer { presenter.clear() }

        presenter.showToast(.success("Saved to Photos"))
        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.toastVisibility, .appearing)

        await advance(clock, by: MavioToastMotion.fadeDelay)
        await waitUntil { presenter.toastVisibility == .visible }
        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")

        await advance(clock, by: .seconds(2))
        await waitUntil { presenter.toastVisibility == .disappearing }
        await advance(clock, by: MavioToastMotion.fadeDelay)
        await waitUntil { presenter.toast == nil && presenter.isToastCoolingDown }

        presenter.showToast(.failure("Delete Failed"))
        XCTAssertNil(presenter.toast)

        await advance(clock, by: MavioToastMotion.fadeDelay)
        await waitUntil { !presenter.isToastCoolingDown }
        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
    }

    func testKeyboardVisibleDiscardsToastArrivals() {
        let presenter = ClipsTaskFeedbackPresenter(clock: ManualFeedbackClock())
        presenter.setKeyboardVisible(true)
        presenter.showToast(.success("Deleted"))
        XCTAssertNil(presenter.toast)
        presenter.clear()
    }

    func testSuccessKeepsCardFullyVisibleForSixTenthsAfterAppearance() async {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.batchSucceeded(batch))

        await clock.waitUntilPendingSleepCount(1)
        await advance(clock, by: .milliseconds(200))
        await waitUntil { presenter.cardVisibility == .visible }
        await advance(clock, by: .milliseconds(599))
        XCTAssertEqual(presenter.cardVisibility, .visible)

        await advance(clock, by: .milliseconds(1))
        await waitUntil { presenter.cardVisibility == .disappearing }
        XCTAssertNil(presenter.toast)

        await advance(clock, by: .milliseconds(200))
        await waitUntil { presenter.card == nil && presenter.toast?.copy == "Saved to Photos" }
        XCTAssertEqual(presenter.toastVisibility, .appearing)
    }

    func testQueuedBatchKeepsCardMountedAndShowsPriorSuccessToast() async {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))

        await clock.waitUntilPendingSleepCount(2)
        await advance(clock, by: .milliseconds(200))
        await waitUntil { presenter.cardVisibility == .visible }
        await advance(clock, by: .milliseconds(600))
        await waitUntil { presenter.toast?.copy == "Saved to Photos" }
        XCTAssertEqual(presenter.card?.batch.id, second.id)
        XCTAssertEqual(presenter.card?.phase, .active)
        XCTAssertNotEqual(presenter.cardVisibility, .disappearing)
    }

    func testQueuedBatchAfterMinimumHoldStillShowsPriorSuccessToast() async {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        await clock.waitUntilPendingSleepCount(1)
        await advance(clock, by: .milliseconds(200))
        await waitUntil { presenter.cardVisibility == .visible }
        await advance(clock, by: .milliseconds(600))
        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))

        await waitUntil { presenter.toast?.copy == "Saved to Photos" }
        XCTAssertEqual(presenter.card?.batch.id, second.id)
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

    func testIdleSilentlyRemovesAbandonedFailedCard() async {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        presenter.consume(.batchFailed(batch, failedIDs: batch.clipIDs))
        presenter.consume(.idle)

        await clock.waitUntilPendingSleepCount(3)
        await advance(clock, by: .milliseconds(200))
        await waitUntil { presenter.cardVisibility == .visible }
        await advance(clock, by: .milliseconds(600))
        await waitUntil { presenter.cardVisibility == .disappearing }
        await advance(clock, by: .milliseconds(200))
        await waitUntil { presenter.card == nil }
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

    func testObscuredContentDoesNotPauseToastClock() async {
        let clock = ManualFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        defer { presenter.clear() }

        presenter.showToast(.success("Deleted"))
        presenter.setContentObscured(true)
        await advance(clock, by: .milliseconds(200))
        await advance(clock, by: .seconds(2))
        await waitUntil { presenter.toastVisibility == .disappearing }
        XCTAssertTrue(presenter.isContentObscured)
    }

    func testClearGenerationFencesExplicitStaleTimerCompletion() async {
        let clock = ManualFeedbackClock(ignoresCancellation: true)
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)

        presenter.showToast(.success("Deleted"))
        await clock.waitUntilPendingSleepCount(1)
        presenter.clear()
        presenter.showToast(.failure("Delete Failed"))
        await clock.waitUntilPendingSleepCount(2)

        await clock.completeOldestIgnoringCancellation()
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
        XCTAssertEqual(presenter.toastVisibility, .appearing)
        presenter.clear()
        await clock.completeAllIgnoringCancellation()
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

    private func advance(_ clock: ManualFeedbackClock, by duration: Duration) async {
        await clock.waitUntilPendingSleep()
        await clock.advance(by: duration)
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        guard !condition() else { return }
        let waiter = PresenterConditionWaiter(condition: condition)
        await waiter.wait()
    }
}

@MainActor
private final class PresenterConditionWaiter {
    private let condition: @MainActor () -> Bool
    private var continuation: CheckedContinuation<Void, Never>?

    init(condition: @escaping @MainActor () -> Bool) {
        self.condition = condition
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            start()
        }
    }

    func start() {
        guard !condition() else {
            continuation?.resume()
            continuation = nil
            return
        }

        withObservationTracking {
            _ = condition()
        } onChange: { [self] in
            Task { @MainActor in start() }
        }
    }
}

private actor ManualFeedbackClock: ClipsFeedbackClock {
    private struct Sleep {
        let id: UUID
        let deadline: Duration
        let continuation: CheckedContinuation<Void, Error>
    }

    private let ignoresCancellation: Bool
    private var now: Duration = .zero
    private var sleeps: [Sleep] = []
    private var returnedSleepCount = 0

    init(ignoresCancellation: Bool = false) {
        self.ignoresCancellation = ignoresCancellation
    }

    func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                sleeps.append(.init(id: id, deadline: now + duration, continuation: continuation))
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
        returnedSleepCount += 1
    }

    func waitUntilPendingSleep() async {
        while sleeps.isEmpty { await Task.yield() }
    }

    func waitUntilPendingSleepCount(_ count: Int) async {
        while sleeps.count < count { await Task.yield() }
    }

    func advance(by duration: Duration) async {
        now += duration
        let due = sleeps.filter { $0.deadline <= now }
        sleeps.removeAll { $0.deadline <= now }
        let expectedReturns = returnedSleepCount + due.count
        due.forEach { $0.continuation.resume() }
        while returnedSleepCount < expectedReturns { await Task.yield() }
        await MainActor.run {}
    }

    func completeOldestIgnoringCancellation() async {
        guard !sleeps.isEmpty else { return }
        let expectedReturns = returnedSleepCount + 1
        sleeps.removeFirst().continuation.resume()
        while returnedSleepCount < expectedReturns { await Task.yield() }
        await MainActor.run {}
    }

    func completeAllIgnoringCancellation() async {
        let pending = sleeps
        sleeps.removeAll()
        let expectedReturns = returnedSleepCount + pending.count
        pending.forEach { $0.continuation.resume() }
        while returnedSleepCount < expectedReturns { await Task.yield() }
        await MainActor.run {}
    }

    private func cancel(_ id: UUID) {
        guard !ignoresCancellation,
              let index = sleeps.firstIndex(where: { $0.id == id })
        else { return }
        sleeps.remove(at: index).continuation.resume(throwing: CancellationError())
    }
}
