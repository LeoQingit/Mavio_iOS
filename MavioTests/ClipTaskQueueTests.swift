import Foundation
import XCTest
@testable import Mavio

@MainActor
final class ClipTaskQueueTests: XCTestCase {
    func testFIFOAndExactDuplicateSuppression() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let ids = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertFalse(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
        XCTAssertFalse(queue.enqueue(.init(operation: .delete, clipIDs: ids)))

        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive()
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
        await executor.finishActive()
        try await waitUntil { !queue.hasWork }
    }

    func testExactDuplicateSuppressionIncludesFailedBatch() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let ids = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(succeeded: [], failed: ids)
        try await waitUntil { queue.failedBatch != nil }

        XCTAssertFalse(queue.enqueue(.init(operation: .download, clipIDs: ids)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
    }

    func testOriginalBatchDuplicateIsSuppressedWhileRevalidatedBatchIsActive() async throws {
        let first = UUID()
        let missing = UUID()
        let second = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in
            [
                Self.item(id: first, displayOrder: 20),
                Self.item(id: second, displayOrder: 10)
            ]
        }
        let originalBatch = ClipTaskBatch(
            operation: .download,
            clipIDs: [first, missing, second]
        )

        XCTAssertTrue(queue.enqueue(originalBatch))
        try await waitUntil { executor.startedBatches.count == 1 }

        XCTAssertEqual(executor.startedBatches[0].clipIDs, [second, first])
        XCTAssertFalse(queue.enqueue(originalBatch))
    }

    func testOriginalBatchDuplicateIsSuppressedWhenOnlyASubsetFails() async throws {
        let ids = [UUID(), UUID(), UUID()]
        let originalBatch = ClipTaskBatch(operation: .download, clipIDs: ids)
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)

        XCTAssertTrue(queue.enqueue(originalBatch))
        try await waitUntil { executor.startedBatches.count == 1 }
        await executor.finishActive(failed: [ids[1]])
        try await waitUntil { queue.failedBatch?.clipIDs == [ids[1]] }

        XCTAssertFalse(queue.enqueue(originalBatch))
    }

    func testSnapshotDoesNotChangeWhenSelectionChanges() {
        let ids = [UUID(), UUID()]
        let batch = ClipTaskBatch(operation: .download, clipIDs: ids)
        var selection = ids

        selection.removeAll()

        XCTAssertEqual(batch.clipIDs, ids)
    }

    func testRevalidationPrunesMissingItemsAndSortsCurrentDisplayOrder() async throws {
        let first = UUID()
        let missing = UUID()
        let second = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in
            [
                Self.item(id: first, displayOrder: 20),
                Self.item(id: second, displayOrder: 10)
            ]
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [first, missing, second])))
        try await waitUntil { executor.startedBatches.count == 1 }

        XCTAssertEqual(executor.startedBatches[0].clipIDs, [second, first])
        XCTAssertEqual(executor.startedItems[0].map(\.clipID), [second, first])
    }

    func testEmptyRevalidatedBatchSkipsWithoutExecuting() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in [] }

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: [UUID()])))
        try await waitUntil { !queue.hasWork }

        XCTAssertTrue(executor.startedBatches.isEmpty)
    }

    func testStitchWithFewerThanTwoRevalidatedItemsSkipsWithoutExecuting() async throws {
        let survivingID = UUID()
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor) { _ in
            [Self.item(id: survivingID, displayOrder: 1)]
        }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: [survivingID, UUID()])))
        try await waitUntil { !queue.hasWork }

        XCTAssertTrue(executor.startedBatches.isEmpty)
    }

    func testStopCurrentRetainsActiveReservationUntilCancellationCompletes() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let firstIDs = [UUID(), UUID()]
        let secondIDs = [UUID(), UUID()]
        let thirdIDs = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: firstIDs)))
        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: secondIDs)))
        try await waitUntil { executor.startedBatches.count == 1 }

        let stopTask = Task { await queue.stopCurrent() }
        try await waitUntil { executor.isCancelling }

        XCTAssertTrue(queue.enqueue(.init(operation: .stitch, clipIDs: thirdIDs)))
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertEqual(queue.activeBatch?.operation, .download)

        await executor.finishCancellation()
        await stopTask.value
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
    }

    func testStopAllRetainsActiveReservationUntilCancellationCompletes() async throws {
        let executor = ControlledClipTaskExecutor()
        let queue = Self.makeQueue(executor: executor)
        let firstIDs = [UUID(), UUID()]
        let nextIDs = [UUID(), UUID()]

        XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: firstIDs)))
        try await waitUntil { executor.startedBatches.count == 1 }

        let stopTask = Task { await queue.stopAll() }
        try await waitUntil { executor.isCancelling }

        XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: nextIDs)))
        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download])
        XCTAssertEqual(queue.activeBatch?.operation, .download)

        await executor.finishCancellation()
        await stopTask.value
        try await waitUntil { executor.startedBatches.count == 2 }

        XCTAssertEqual(executor.startedBatches.map(\.operation), [.download, .delete])
    }

    private static func makeQueue(
        executor: ControlledClipTaskExecutor,
        resolveItems: @escaping ClipTaskQueue.ItemResolver = { ids in
            ids.enumerated().map { index, id in
                item(id: id, displayOrder: index)
            }
        }
    ) -> ClipTaskQueue {
        ClipTaskQueue(executor: executor, resolveItems: resolveItems)
    }

    private static func item(id: UUID, displayOrder: Int) -> ClipTaskItem {
        ClipTaskItem(
            clipID: id,
            displayOrder: displayOrder,
            title: "Clip \(displayOrder)",
            duration: 1,
            thumbnailURL: nil
        )
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)

        while !condition() {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

@MainActor
private final class ControlledClipTaskExecutor: ClipTaskExecuting {
    private struct ActiveExecution {
        let batch: ClipTaskBatch
        let continuation: CheckedContinuation<ClipTaskExecutionResult, Never>
    }

    private var activeExecutions: [ActiveExecution] = []
    private var cancellationContinuation: CheckedContinuation<Void, Never>?

    private(set) var startedBatches: [ClipTaskBatch] = []
    private(set) var startedItems: [[ClipTaskItem]] = []
    private(set) var isCancelling = false

    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult {
        startedBatches.append(batch)
        startedItems.append(items)

        return await withCheckedContinuation { continuation in
            activeExecutions.append(.init(batch: batch, continuation: continuation))
        }
    }

    func cancelCurrent() async {
        guard !activeExecutions.isEmpty else { return }
        isCancelling = true
        await withCheckedContinuation { continuation in
            cancellationContinuation = continuation
        }
        isCancelling = false

        let active = activeExecutions.removeFirst()
        active.continuation.resume(
            returning: .init(succeededIDs: [], failedIDs: [])
        )
    }

    func finishCancellation() async {
        let continuation = cancellationContinuation
        cancellationContinuation = nil
        continuation?.resume()
    }

    func finishActive(succeeded: [UUID]? = nil, failed: [UUID] = []) async {
        guard !activeExecutions.isEmpty else { return }
        let active = activeExecutions.removeFirst()
        let succeededIDs = succeeded ?? active.batch.clipIDs.filter { !failed.contains($0) }
        active.continuation.resume(
            returning: .init(succeededIDs: succeededIDs, failedIDs: failed)
        )
    }
}
