import Foundation
import XCTest
@testable import Mavio

@MainActor
final class ClipsTaskFeedbackPresenterTests: XCTestCase {
    func testToastTimerStartsAfterFadeInAndDropsConcurrentEvents() async throws {
        let clock = TestFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        defer { presenter.clear() }

        presenter.showToast(.success("Saved to Photos"))
        presenter.showToast(.failure("Delete Failed"))

        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.toastVisibility, .appearing)

        try await Self.advance(clock, by: MavioToastMotion.fadeDelay)
        XCTAssertEqual(presenter.toastVisibility, .visible)

        try await Self.advance(clock, by: .seconds(2))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.toastVisibility, .disappearing)

        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")

        try await Self.advance(clock, by: MavioToastMotion.fadeDelay)
        XCTAssertNil(presenter.toast)
        XCTAssertTrue(presenter.isToastCoolingDown)

        presenter.showToast(.failure("Delete Failed"))
        XCTAssertNil(presenter.toast)

        try await Self.advance(clock, by: MavioToastMotion.fadeDelay)
        XCTAssertFalse(presenter.isToastCoolingDown)

        presenter.showToast(.failure("Delete Failed"))
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
    }

    func testKeyboardVisibleDiscardsToastArrivals() {
        let presenter = ClipsTaskFeedbackPresenter(clock: TestFeedbackClock())

        presenter.setKeyboardVisible(true)
        presenter.showToast(.success("Deleted"))

        XCTAssertNil(presenter.toast)
        presenter.clear()
    }

    func testSuccessWaitsForMinimumCardHoldThenFadesCardBeforeBottomToast() async throws {
        let clock = TestFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let batch = Self.batch(operation: .download)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(batch, Self.item()))
        try await Self.advance(clock, by: MavioToastMotion.fadeDelay)
        presenter.consume(.batchSucceeded(batch))

        XCTAssertNotNil(presenter.card)
        XCTAssertNil(presenter.toast)

        try await Self.advance(clock, by: .milliseconds(600))
        XCTAssertEqual(presenter.cardVisibility, .disappearing)
        XCTAssertNil(presenter.toast)

        try await Self.advance(clock, by: MavioToastMotion.fadeDelay)
        XCTAssertNil(presenter.card)
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.toastVisibility, .appearing)
    }

    func testQueuedBatchKeepsCardMountedAndPresentsPriorSuccessToast() async throws {
        let clock = TestFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))

        try await Self.advance(clock, by: .milliseconds(600))

        XCTAssertEqual(presenter.card?.batch.id, second.id)
        XCTAssertEqual(presenter.card?.phase, .active)
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
        XCTAssertEqual(presenter.cardVisibility, .appearing)
    }

    func testQueuedBatchAfterMinimumHoldStillPresentsPriorSuccessToast() async throws {
        let clock = TestFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let first = Self.batch(operation: .download)
        let second = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(first, Self.item(title: "Clip 01")))
        try await Self.advance(clock, by: .milliseconds(600))
        presenter.consume(.batchSucceeded(first))
        presenter.consume(.batchStarted(second, Self.item(title: "Clip 02")))
        await Self.settle()

        XCTAssertEqual(presenter.card?.batch.id, second.id)
        XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
    }

    func testFailureKeepsFailedCardAndWarningToastAndStartReplacesIt() {
        let clock = TestFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        let failed = Self.batch(operation: .delete)
        let retry = Self.batch(operation: .delete)
        defer { presenter.clear() }

        presenter.consume(.batchStarted(failed, Self.item(title: "Clip 01")))
        presenter.consume(.batchFailed(failed, failedIDs: failed.clipIDs))

        XCTAssertEqual(presenter.card?.phase, .failed)
        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
        XCTAssertEqual(presenter.toast?.style, .warning)

        presenter.consume(.batchStarted(retry, Self.item(title: "Clip 02")))

        XCTAssertEqual(presenter.card?.batch.id, retry.id)
        XCTAssertEqual(presenter.card?.phase, .active)
        XCTAssertEqual(presenter.cardContentTransition, .crossfading)
    }

    func testObscuredContentDoesNotPauseToastClock() async throws {
        let clock = TestFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)
        defer { presenter.clear() }

        presenter.showToast(.success("Deleted"))
        presenter.setContentObscured(true)
        try await Self.advance(clock, by: MavioToastMotion.fadeDelay)
        try await Self.advance(clock, by: .seconds(2))

        XCTAssertTrue(presenter.isContentObscured)
        XCTAssertEqual(presenter.toastVisibility, .disappearing)
    }

    func testClearGenerationFencesStaleTimerCompletion() async throws {
        let clock = StubbornFeedbackClock()
        let presenter = ClipsTaskFeedbackPresenter(clock: clock)

        presenter.showToast(.success("Deleted"))
        await clock.waitUntilSleepScheduled()
        presenter.clear()
        presenter.showToast(.failure("Delete Failed"))

        await clock.resumeOldestIgnoringCancellation()
        await Task.yield()

        XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
        XCTAssertEqual(presenter.toastVisibility, .appearing)
        presenter.clear()
        await clock.resumeAllIgnoringCancellation()
    }

    private static func batch(operation: ClipTaskOperation) -> ClipTaskBatch {
        .init(operation: operation, clipIDs: [UUID()])
    }

    private static func item(title: String = "Clip 01") -> ClipTaskItem {
        .init(
            clipID: UUID(),
            displayOrder: 0,
            title: title,
            duration: 12,
            thumbnailURL: nil
        )
    }

    private static func advance(_ clock: TestFeedbackClock, by duration: Duration) async throws {
        try await clock.advanceNext(expected: duration)
        await settle()
    }

    private static func settle() async {
        for _ in 0..<4 {
            await Task.yield()
        }
    }
}

private actor TestFeedbackClock: ClipsFeedbackClock {
    private struct Waiter {
        let id: UUID
        let duration: Duration
        let continuation: CheckedContinuation<Void, Error>
    }

    private struct AdvanceWaiter {
        let duration: Duration
        let continuation: CheckedContinuation<Void, Never>
    }

    private var waiters: [Waiter] = []
    private var cancelledIDs: Set<UUID> = []
    private var advanceWaiters: [AdvanceWaiter] = []

    func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                guard cancelledIDs.remove(id) == nil else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                waiters.append(.init(id: id, duration: duration, continuation: continuation))
                resumeAdvanceWaiter(for: duration)
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    func advanceNext(expected duration: Duration) async throws {
        while true {
            if let index = waiters.firstIndex(where: { $0.duration == duration }) {
                let waiter = waiters.remove(at: index)
                waiter.continuation.resume()
                return
            }
            await withCheckedContinuation { continuation in
                advanceWaiters.append(.init(duration: duration, continuation: continuation))
            }
        }
    }

    private func cancel(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else {
            cancelledIDs.insert(id)
            return
        }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    private func resumeAdvanceWaiter(for duration: Duration) {
        guard let index = advanceWaiters.firstIndex(where: { $0.duration == duration }) else { return }
        advanceWaiters.remove(at: index).continuation.resume()
    }
}

private actor StubbornFeedbackClock: ClipsFeedbackClock {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var scheduleWaiters: [CheckedContinuation<Void, Never>] = []

    func sleep(for duration: Duration) async throws {
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
            let schedules = scheduleWaiters
            scheduleWaiters.removeAll()
            schedules.forEach { $0.resume() }
        }
    }

    func waitUntilSleepScheduled() async {
        guard waiters.isEmpty else { return }
        await withCheckedContinuation { scheduleWaiters.append($0) }
    }

    func resumeOldestIgnoringCancellation() {
        guard !waiters.isEmpty else { return }
        waiters.removeFirst().resume()
    }

    func resumeAllIgnoringCancellation() {
        let continuations = waiters
        waiters.removeAll()
        continuations.forEach { $0.resume() }
    }
}
